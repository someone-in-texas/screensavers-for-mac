import AppKit

struct WallpaperDesktopImage {
    let url: URL
    let options: [NSWorkspace.DesktopImageOptionKey: Any]
}

protocol WallpaperDesktopAccess {
    func current(display: UInt32) -> WallpaperDesktopImage?
    func set(_ image: WallpaperDesktopImage, display: UInt32) throws
}

struct SystemWallpaperDesktop: WallpaperDesktopAccess {
    static func screen(_ display: UInt32) -> NSScreen? {
        NSScreen.screens.first { WallpaperTransport.displayID($0) == display }
    }
    func current(display: UInt32) -> WallpaperDesktopImage? {
        guard let screen = Self.screen(display), let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        return WallpaperDesktopImage(url: url, options: NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:])
    }
    func set(_ image: WallpaperDesktopImage, display: UInt32) throws {
        guard let screen = Self.screen(display) else { throw WallpaperError.displayMissing }
        try NSWorkspace.shared.setDesktopImageURL(image.url, for: screen, options: image.options)
    }
}

enum WallpaperError: LocalizedError {
    case displayMissing, imageFailed, desktopChanged
    var errorDescription: String? {
        switch self {
        case .displayMissing: return "The display is no longer connected."
        case .imageFailed: return "The wallpaper image could not be saved."
        case .desktopChanged: return "The wallpaper or Space changed. Pairing has paused to preserve your selection."
        }
    }
}

/// Injectable desktop API: automated tests never call NSWorkspace's setter.
/// Two image slots and one restoration copy per display bound disk use and alternate URLs to avoid
/// same-URL wallpaper caching. Prototype scope is the current Space only.
final class WallpaperInstallation {
    let root: URL
    private let desktop: WallpaperDesktopAccess
    private var originals: [UInt32: WallpaperDesktopImage] = [:]
    private var owned: [UInt32: URL] = [:]
    private var slots: [UInt32: Int] = [:]
    var canRestore: Bool { !originals.isEmpty }
    init(root: URL, desktop: WallpaperDesktopAccess) { self.root = root; self.desktop = desktop }
    func apply(_ image: CGImage, display: UInt32) throws {
        let current = desktop.current(display: display)
        if let previous = owned[display], current?.url != previous { throw WallpaperError.desktopChanged }
        var original = current
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // A previous app run may have left one of our rotating files selected.
        // Preserve its bytes before either slot is reused, so Restore still works.
        if originals[display] == nil, let current, current.url.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL {
            let backup = root.appendingPathComponent("restore-\(display).png")
            if current.url != backup { try Data(contentsOf: current.url).write(to: backup, options: .atomic) }
            original = WallpaperDesktopImage(url: backup, options: current.options)
        }
        let currentSlot = current?.url.lastPathComponent == "display-\(display)-1.png" ? 1 : 0
        let slot = 1 - (slots[display] ?? currentSlot)
        let url = root.appendingPathComponent("display-\(display)-\(slot).png")
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw WallpaperError.imageFailed }
        try data.write(to: url, options: .atomic)
        try desktop.set(WallpaperDesktopImage(url: url, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                                                                 .allowClipping: false]), display: display)
        if originals[display] == nil { originals[display] = original }
        owned[display] = url; slots[display] = slot
    }
    func restore() throws {
        for display in Array(originals.keys) {
            guard let current = desktop.current(display: display) else { continue }
            // Never replace a user's intervening System Settings choice.
            if current.url == owned[display], let original = originals[display] {
                try desktop.set(original, display: display)
            }
            originals.removeValue(forKey: display); owned.removeValue(forKey: display)
        }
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
    private let commit: (CGImage) throws -> Void
    private let completion: (Error?) -> Void
    private let pixels: CGSize
    private let layer: CALayer
    private var window: NSWindow?
    private var timer: Timer?
    private var started = 0.0
    private var committed = false
    private(set) var finished = false
    var isAnimating: Bool { timer != nil && !committed }
    init(renderer: WallpaperRenderer, size: CGSize, scale: CGFloat, duration: Double,
         layer: CALayer, window: NSWindow? = nil,
         commit: @escaping (CGImage) throws -> Void, completion: @escaping (Error?) -> Void) {
        self.renderer = renderer; self.curve = WallpaperSlowdown(duration: duration)
        self.layer = layer; self.window = window; self.commit = commit; self.completion = completion
        pixels = DiagonalsScene.renderSize(size, scale: scale)
        layer.bounds = CGRect(origin: .zero, size: size); layer.contentsScale = scale
    }
    func start(now: Double = ProcessInfo.processInfo.systemUptime, scheduled: Bool = true) {
        guard !finished, timer == nil else { return }
        started = now; tick(now: now)
        guard !finished, scheduled else { return }
        let timer = Timer(timeInterval: 1/30.0, repeats: true) { [weak self] _ in self?.tick(now: ProcessInfo.processInfo.systemUptime) }
        self.timer = timer; RunLoop.main.add(timer, forMode: .common)
    }
    func tick(now: Double) {
        guard !finished else { return }
        let time = max(0, now - started)
        if committed {
            if time >= curve.duration + 0.25 { cancel(); completion(nil) }
            return
        }
        let offset = curve.offset(at: time)
        if !curve.finished(at: time) {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            renderer.present(layer, size: layer.bounds.size, offset: offset)
            CATransaction.commit()
            return
        }
        guard let image = renderer.image(size: pixels, offset: offset) else {
            cancel(); completion(WallpaperError.imageFailed); return
        }
        // Replace the Metal surface with the same still used by the desktop API.
        renderer.stop(); layer.sublayers?.forEach { $0.removeFromSuperlayer() }; layer.contents = image
        do {
            try commit(image); committed = true
            // Direct freeze needs no overlay grace period.
            if window == nil { cancel(); completion(nil) }
        } catch { cancel(); completion(error) }
    }
    func cancel() {
        guard !finished else { return }; finished = true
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
    private var workspaceObservers: [NSObjectProtocol] = []
    private var screenObserver: NSObjectProtocol?
    var slowToFreeze = true
    var statusChanged: ((String) -> Void)?
    var enabled: Bool { pairing.enabled }
    var canRestore: Bool { installation.canRestore }
    override init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Screensavers for Mac/Wallpaper Prototype", isDirectory: true)
        installation = WallpaperInstallation(root: root, desktop: SystemWallpaperDesktop())
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(receive(_:)),
            name: WallpaperTransport.name, object: nil, suspensionBehavior: .deliverImmediately)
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
        cancelTransitions(); pairing.setEnabled(enabled)
        statusChanged?(enabled ? "Pairing on for Diagonals while this app runs. Start a new screen-saver session."
                               : "Pairing off. Your current wallpaper stays in place.")
    }
    private func invalidateSessions() {
        cancelTransitions(); pairing.setEnabled(enabled)
        if enabled { statusChanged?("Display, Space or session changed; waiting for a new Diagonals session.") }
    }
    @objc private func receive(_ notification: Notification) {
        guard let message = WallpaperMessage.decode(notification.object),
              SystemWallpaperDesktop.screen(message.display) != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let grant = pairing.begin(message, now: now) {
            transitions.removeValue(forKey: message.display)?.cancel()
            WallpaperTransport.post(grant)
            statusChanged?("Diagonals connected. Waiting for the screen saver to finish.")
        } else if let checkpoint = pairing.finish(message, now: now) {
            showOnDesktop(checkpoint, display: message.display)
        }
    }
    func showOnDesktop(_ checkpoint: WallpaperCheckpoint, display: UInt32) {
        guard let screen = SystemWallpaperDesktop.screen(display), let renderer = WallpaperRenderers.make(checkpoint) else { return }
        transitions.removeValue(forKey: display)?.cancel()
        let duration = slowToFreeze && renderer.allowsMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1.5 : 0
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
            duration: duration, layer: root, window: overlay, commit: { [weak self] image in
                guard let self else { return }; try self.installation.apply(image, display: display)
            }, completion: { [weak self] error in
                guard let self else { return }
                self.transitions.removeValue(forKey: display)
                if let error { self.setEnabled(false); self.statusChanged?(error.localizedDescription) }
                else { self.statusChanged?("Wallpaper frozen. No animation is running on the desktop.") }
            })
        transitions[display] = transition
        transition.start(); if !transition.finished { overlay?.orderFrontRegardless() }
    }
    func preview(_ checkpoint: WallpaperCheckpoint) {
        previewTransition?.cancel(); previewWindow?.close()
        guard let renderer = WallpaperRenderers.make(checkpoint) else { return }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 560),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.delegate = self
        window.title = "Diagonals — transition preview (wallpaper unchanged)"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 560)); view.wantsLayer = true
        window.contentView = view; window.center(); window.makeKeyAndOrderFront(nil); previewWindow = window
        let duration = slowToFreeze && renderer.allowsMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1.5 : 0
        let transition = WallpaperTransition(renderer: renderer, size: view.bounds.size, scale: window.backingScaleFactor,
            duration: duration, layer: view.layer!, commit: { _ in }, completion: { _ in })
        previewTransition = transition; transition.start()
    }
    func restore() {
        setEnabled(false)
        do { try installation.restore(); statusChanged?("Previous wallpaper restored where this prototype still owned the selection.") }
        catch { statusChanged?("Restore failed: \(error.localizedDescription)") }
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
