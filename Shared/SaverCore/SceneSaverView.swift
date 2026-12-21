import AppKit
import ScreenSaver

class SceneSaverView: ScreenSaverView {
    let scene: SaverScene
    let store: SettingsStore
    private var configuration: SaverConfiguration?
    private var previewWatchdog: Timer?
    private var lastHostFrame: TimeInterval?
    private var stopped = false
    var fallbackInterval: TimeInterval? { isPreview ? 1.0 / 30 : nil }
    private var buffer: CGContext?
    private var bufferSize = CGSize.zero
    private let sceneLayer=CALayer()
    private var wallpaperPublisher: WallpaperPublisher?
    var wallpaperChannel: Notification.Name? {
        WallpaperPublisher.isSystemHost ? WallpaperTransport.name : nil
    }
    init?(frame: NSRect, isPreview: Bool, kind: SaverKind, scene: SaverScene? = nil, settingsStore: SettingsStore? = nil) {
        store = settingsStore ?? SettingsStore(kind)
        if let scene { self.scene = scene }
        else { self.scene = SceneFactory.make(kind, store: store, isPreview: isPreview) }
        super.init(frame: frame, isPreview: isPreview)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        animationTimeInterval = 1.0 / (kind == .cityDrift || kind == .paperSky || kind == .diagonals ? 60 : 30)
        self.scene.apply(store.value)
        autoresizingMask = [.width, .height]
    }
    required init?(coder: NSCoder) { nil }
    override var isOpaque: Bool { true }
    override func startAnimation() {
        guard previewWatchdog == nil else { return }
        stopped = false
        lastHostFrame = nil
        scene.apply(store.value); scene.start(); super.startAnimation()
        if !presentLayers() { needsDisplay = true }
        // Some Settings hosts stop requesting preview frames after Options closes.
        // Only fill a real callback gap, never run a competing animation clock.
        if let interval = fallbackInterval {
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] timer in
                guard let self, self.previewWatchdog === timer, self.window != nil else { return }
                if let last = self.lastHostFrame, ProcessInfo.processInfo.systemUptime - last < 0.2 { return }
                self.renderPreviewFrame()
            }
            previewWatchdog = timer; RunLoop.main.add(timer, forMode: .common)
        }
    }
    override func stopAnimation() {
        stopped = true
        previewWatchdog?.invalidate(); previewWatchdog = nil
        // Capture state before stop destroys rendering resources. The receiving
        // app owns any desktop transition; this host must stop immediately.
        if let source = scene as? WallpaperSource { wallpaperPublisher?.finish(source: source) }
        wallpaperPublisher = nil
        scene.stop(); super.stopAnimation()
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        // Switching savers can remove the old view without pressing Done.
        // Release its sheet so the host can present the next saver's options.
        if window != nil && newWindow !== window {
            configuration?.dismiss(returnCode: .cancel)
            if newWindow == nil { stopAnimation() }
        }
        super.viewWillMove(toWindow: newWindow)
    }
    override func animateOneFrame() {
        guard !stopped else { return }
        lastHostFrame = ProcessInfo.processInfo.systemUptime
        renderPreviewFrame()
    }
    func renderPreviewFrame() {
        if !presentLayers() { needsDisplay = true }
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if !presentLayers() { needsDisplay = true }
    }
    override func layout() { super.layout(); if !presentLayers() { needsDisplay = true } }
    private func presentLayers() -> Bool {
        guard bounds.width > 0, bounds.height > 0, let layer else { return false }
        if !stopped, !isPreview, wallpaperPublisher == nil, store.kind.wallpaperStateType != nil,
           scene is WallpaperSource, isAnimating,
           let channel = wallpaperChannel, let screen = window?.screen,
           let display = WallpaperTransport.displayID(screen) {
            wallpaperPublisher = WallpaperPublisher(kind: store.kind, display: display, notificationName: channel)
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.contentsScale = window?.backingScaleFactor ?? 1
        // legacyScreenSaver can make a Retina view twice as large as its
        // enclosing viewport. Fit the visible region in local coordinates,
        // leaving AppKit's backing layer geometry under the host's control.
        let viewport=presentationBounds
        if sceneLayer.superlayer !== layer {sceneLayer.removeFromSuperlayer();layer.addSublayer(sceneLayer)}
        sceneLayer.name="scene-viewport"
        sceneLayer.bounds=CGRect(origin:.zero,size:viewport.size)
        sceneLayer.position=CGPoint(x:viewport.midX,y:viewport.midY)
        sceneLayer.contentsScale=layer.contentsScale
        sceneLayer.masksToBounds=true
        let presented = stopped || scene.updateLayer(sceneLayer, size: viewport.size, time: ProcessInfo.processInfo.systemUptime, date: Date())
        CATransaction.commit()
        return presented
    }
    private var presentationBounds:CGRect {
        let visible=visibleRect.intersection(bounds)
        return visible.width>0 && visible.height>0 ? visible:bounds
    }
    override func draw(_ rect: NSRect) {
        guard !stopped, !presentLayers() else { return }
        guard bounds.width > 0, bounds.height > 0, let target = NSGraphicsContext.current?.cgContext else { return }
        let viewport=presentationBounds
        let size = Mercator.renderSize(viewport.size)
        let pixels = CGSize(width: ceil(size.width), height: ceil(size.height))
        if buffer == nil || bufferSize != pixels {
            buffer = bitmap(width: Int(pixels.width), height: Int(pixels.height)); bufferSize = pixels
        }
        guard let buffer else { return }
        scene.draw(in: buffer, size: pixels, time: ProcessInfo.processInfo.systemUptime, date: Date())
        if let image = buffer.makeImage() { target.interpolationQuality = .high; target.draw(image, in: viewport) }
    }
    override var hasConfigureSheet: Bool { true }
    override var configureSheet: NSWindow? {
        // Hosts may query this property repeatedly before/during presentation.
        // Replacing a live controller leaves a stale sheet/modal session behind.
        if configuration == nil {
            let changed: (SaverSettings) -> Void = { [weak self] settings in
                self?.scene.apply(settings); self?.needsDisplay = true
            }
            configuration = scene.configuration(store: store, changed: changed) ?? ConfigurationController(store: store, changed: changed)
        }
        configuration?.prepareForPresentation()
        return configuration?.window
    }
    deinit { previewWatchdog?.invalidate(); configuration?.dismiss(returnCode: .cancel); scene.stop() }
}
