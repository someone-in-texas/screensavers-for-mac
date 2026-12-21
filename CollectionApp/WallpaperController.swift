import AppKit
import ImageIO

enum WallpaperPNG {
    private static let queue = DispatchQueue(label: "com.someoneintexas.screensavers.wallpaper.png", qos: .userInitiated)

    static func encode(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw WallpaperError.imageFailed
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw WallpaperError.imageFailed }
        return data as Data
    }

    static func prepare(_ image: CGImage, completion: @escaping (Result<Data, Error>) -> Void) -> DispatchWorkItem {
        let work = DispatchWorkItem {
            let result = Result { try encode(image) }
            DispatchQueue.main.async { completion(result) }
        }
        queue.async(execute: work)
        return work
    }
}

private final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Runs in the collection app, never the screen-saver host. A short-lived,
/// click-through desktop window is removed after installing its exact final frame.
final class WallpaperTransition {
    private let renderer: WallpaperRenderer
    private let curve: WallpaperSlowdown
    enum Output {
        case still((CGImage) throws -> Void)
        case png((Data) throws -> Void)
    }
    private let output: Output
    private var encoding: DispatchWorkItem?
    private var scheduled = false
    private var settlingUntil: Double?
    private let confirmed: () -> Bool
    private let completion: (Error?) -> Void
    private let size: CGSize
    private let scale: CGFloat
    private let layer: CALayer
    private var window: NSWindow?
    private var timer: Timer?
    private var started = 0.0
    private(set) var finished = false
    var isAnimating: Bool { timer != nil && settlingUntil == nil }
    init(renderer: WallpaperRenderer, size: CGSize, scale: CGFloat, duration: Double,
         layer: CALayer, window: NSWindow? = nil,
         output: Output, confirmed: @escaping () -> Bool = { true }, completion: @escaping (Error?) -> Void) {
        self.renderer = renderer; self.curve = WallpaperSlowdown(duration: duration)
        self.layer = layer; self.window = window; self.output = output; self.completion = completion
        self.size = size; self.scale = scale; self.confirmed = confirmed
        layer.bounds = CGRect(origin: .zero, size: size); layer.contentsScale = scale
    }
    func start(now: Double = ProcessInfo.processInfo.systemUptime, scheduled: Bool = true) {
        guard !finished, timer == nil, encoding == nil, settlingUntil == nil else { return }
        self.scheduled = scheduled
        started = now; tick(now: now)
        guard !finished, scheduled, encoding == nil, settlingUntil == nil else { return }
        let timer = Timer(timeInterval: 1/30.0, repeats: true) { [weak self] _ in self?.tick(now: ProcessInfo.processInfo.systemUptime) }
        self.timer = timer; RunLoop.main.add(timer, forMode: .common)
    }
    func tick(now: Double) {
        guard !finished, encoding == nil else { return }
        let time = max(0, now - started)
        if let settlingUntil {
            guard now >= settlingUntil else { return }
            if confirmed() { cancel(); completion(nil) }
            else if now >= settlingUntil + 3 { cancel(); completion(WallpaperError.unconfirmed) }
            return
        }
        let offset = curve.offset(at: time)
        if !curve.finished(at: time) {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            renderer.present(layer, size: layer.bounds.size, offset: offset)
            CATransaction.commit()
            return
        }
        guard let image = renderer.image(size: size, scale: scale, offset: offset) else {
            cancel(); completion(WallpaperError.imageFailed); return
        }
        // Replace the moving layers with the same still used by the desktop API.
        timer?.invalidate(); timer = nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        renderer.stop(); layer.contents = image
        CATransaction.commit()
        switch output {
        case .still(let commit):
            finish(now: now) { try commit(image) }
        case .png(let commit):
            encoding = WallpaperPNG.prepare(image) { [weak self] result in
                guard let self, !self.finished else { return }
                self.encoding = nil
                self.finish(now: ProcessInfo.processInfo.systemUptime) { try commit(result.get()) }
            }
        }
    }

    private func finish(now: Double, commit: () throws -> Void) {
        do { try commit() }
        catch { cancel(); completion(error); return }
        guard !finished else { return }
        if window == nil && confirmed() { cancel(); completion(nil); return }
        // The setter returns before the new URL is always readable. Do not
        // claim success or remove the overlay until AppKit reports the image.
        settlingUntil = now + (window == nil ? 0 : 0.25)
        if scheduled {
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                self?.tick(now: ProcessInfo.processInfo.systemUptime)
            }
            self.timer = timer; RunLoop.main.add(timer, forMode: .common)
        }
    }

    func cancel() {
        guard !finished else { return }; finished = true
        encoding?.cancel(); encoding = nil
        timer?.invalidate(); timer = nil; renderer.stop()
        window?.orderOut(nil); window?.close(); window = nil
    }
    deinit { cancel() }
}

final class WallpaperController: NSObject, NSWindowDelegate {
    private var pairing = WallpaperPairing()
    private var transitions: [UInt32: WallpaperTransition] = [:]
    private var previewTransition: WallpaperTransition?
    private var previewWindow: NSWindow?
    private let installation: WallpaperInstallation
    private let notificationName: Notification.Name
    private let settingsRunning: () -> Bool
    private let settingsHint = "Pairing on. Quit System Settings, then start a new screen saver session."
    private var workspaceObservers: [NSObjectProtocol] = []
    private var screenObserver: NSObjectProtocol?
    enum Motion: Int, CaseIterable {
        case freeze, gentle, long
        var duration: Double {
            switch self {
            case .freeze: return 0
            case .gentle: return 1.5
            case .long: return 3
            }
        }
    }
    var motion = Motion.gentle
    private func duration(for renderer: WallpaperRenderer) -> Double {
        renderer.allowsMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? motion.duration : 0
    }
    var statusChanged: ((String) -> Void)?
    var enabled: Bool { pairing.enabled }
    var canRestore: Bool { installation.canRestore }
    var folder: URL { installation.root }
    var hasPendingWork: Bool { !transitions.isEmpty || previewTransition?.finished == false }
    override convenience init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Screensavers for Mac/Wallpaper", isDirectory: true)
        self.init(installation: WallpaperInstallation(root: root, desktop: SystemWallpaperDesktop()),
                  notificationName: WallpaperTransport.name)
    }
    init(installation: WallpaperInstallation, notificationName: Notification.Name,
         settingsRunning: @escaping () -> Bool = {
             !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").isEmpty
         }) {
        self.installation = installation; self.notificationName = notificationName
        self.settingsRunning = settingsRunning
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(receive(_:)),
            name: notificationName, object: nil, suspensionBehavior: .deliverImmediately)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.activeSpaceDidChangeNotification] {
            workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.invalidateSessions()
            })
        }
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in self?.invalidateSessions() }
    }
    func setEnabled(_ enabled: Bool) {
        cancelTransitions()
        installation.arm(displays: enabled ? NSScreen.screens.compactMap(WallpaperTransport.displayID) : [])
        pairing.setEnabled(enabled && installation.hasTargets)
        if enabled && !pairing.enabled { statusChanged?(WallpaperError.desktopUnavailable.localizedDescription); return }
        if enabled && settingsRunning() { statusChanged?(settingsHint); return }
        statusChanged?(enabled ? "Pairing on. Start a new session with a supported screen saver."
                               : "Pairing off. Your current wallpaper stays in place.")
    }
    private func invalidateSessions() {
        let interrupted = enabled || !transitions.isEmpty
        cancelTransitions(); pairing.setEnabled(false); installation.interrupt()
        previewTransition?.cancel(); previewWindow?.close()
        if interrupted { statusChanged?("Display, Space or session changed. Turn pairing back on to resume.") }
    }
    @objc private func receive(_ notification: Notification) {
        guard enabled, let message = WallpaperMessage.decode(notification.object), message.action != .grant,
              installation.isArmed(message.display),
              SystemWallpaperDesktop.screen(message.display) != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // System Settings can run a second, display-sized legacyScreenSaver
        // with isPreview == false. Decline the entire session, even if Settings
        // exits before the host sends its final frame.
        if settingsRunning() {
            pairing.supersede(display: message.display, now: now)
            statusChanged?(settingsHint)
            return
        }
        if let grant = pairing.begin(message, now: now) {
            transitions.removeValue(forKey: message.display)?.cancel()
            WallpaperTransport.post(grant, name: notificationName)
            statusChanged?(message.kind.title + " connected. Waiting for the screen saver to finish.")
        } else if let checkpoint = pairing.finish(message, now: now) {
            showOnDesktop(checkpoint, display: message.display, automatic: true)
        }
    }
    func showOnDesktop(_ checkpoint: WallpaperCheckpoint, display: UInt32, automatic: Bool = false) {
        guard let screen = SystemWallpaperDesktop.screen(display), let renderer = WallpaperRenderers.make(checkpoint) else {
            statusChanged?("The display or artwork is unavailable.")
            return
        }
        if !automatic { pairing.supersede(display: display) }
        transitions.removeValue(forKey: display)?.cancel()
        let target: WallpaperDesktopImage
        do { target = try installation.target(display: display, automatic: automatic) }
        catch { setEnabled(false); statusChanged?(error.localizedDescription); return }
        statusChanged?("Preparing wallpaper for " + screen.localizedName + "…")
        let duration = duration(for: renderer)
        let root = CALayer()
        var overlay: NSWindow?
        if duration > 0 {
            let window = WallpaperWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.ignoresMouseEvents = true; window.hasShadow = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.stationary, .ignoresCycle]
            let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size)); view.wantsLayer = true; view.layer = root
            window.contentView = view; overlay = window
        }
        let transition = WallpaperTransition(renderer: renderer, size: screen.frame.size, scale: screen.backingScaleFactor,
            duration: duration, layer: root, window: overlay, output: .png { [weak self] data in
                try self?.installation.apply(data, display: display, expecting: target)
            }, confirmed: { [weak self] in
                self?.installation.confirmed(display: display) == true
            }, completion: { [weak self] error in
                guard let self else { return }
                self.transitions.removeValue(forKey: display)
                if let error { self.setEnabled(false); self.statusChanged?(error.localizedDescription) }
                else { self.statusChanged?("Wallpaper set on " + screen.localizedName + ". Restore Previous is available until you quit.") }
            })
        transitions[display] = transition
        transition.start(); if !transition.finished { overlay?.orderFrontRegardless() }
    }
    func preview(_ checkpoint: WallpaperCheckpoint, aspect: CGSize) {
        previewTransition?.cancel(); previewWindow?.close()
        guard let renderer = WallpaperRenderers.make(checkpoint) else { return }
        let visible = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1000, height: 700)
        let factor = min(min(960, visible.width * 0.9) / aspect.width, min(720, visible.height * 0.85) / aspect.height)
        let frame = NSRect(x: 0, y: 0, width: floor(aspect.width * factor), height: floor(aspect.height * factor))
        let window = NSWindow(contentRect: frame,
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.delegate = self
        window.title = (SaverKind(rawValue: checkpoint.kind)?.title ?? "Wallpaper") + " — preview (desktop unchanged)"
        let view = NSView(frame: frame); view.wantsLayer = true
        window.contentView = view; window.center(); window.makeKeyAndOrderFront(nil); previewWindow = window
        let duration = duration(for: renderer)
        let transition = WallpaperTransition(renderer: renderer, size: view.bounds.size, scale: window.backingScaleFactor,
            duration: duration, layer: view.layer!, output: .still { _ in }, completion: { [weak self] error in
                if let error { self?.statusChanged?(error.localizedDescription) }
            })
        previewTransition = transition; transition.start()
    }
    func restore() {
        setEnabled(false)
        statusChanged?(installation.restore().summary)
    }
    private func cancelTransitions() { transitions.values.forEach { $0.cancel() }; transitions.removeAll() }
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === previewWindow else { return }
        previewTransition?.cancel(); previewTransition = nil; previewWindow = nil
    }
    func stop() { setEnabled(false); previewTransition?.cancel(); previewWindow?.close(); previewWindow = nil }
    deinit {
        cancelTransitions(); previewTransition?.cancel()
        DistributedNotificationCenter.default().removeObserver(self)
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }
}
