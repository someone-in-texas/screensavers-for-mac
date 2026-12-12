import AppKit
import ImageIO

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
    case displayMissing, imageFailed, desktopChanged, desktopUnavailable
    var errorDescription: String? {
        switch self {
        case .desktopUnavailable: return "Can’t identify the current wallpaper for restoration. Your desktop is unchanged."
        case .displayMissing: return "The display is no longer connected."
        case .imageFailed: return "The wallpaper image could not be saved."
        case .desktopChanged: return "The wallpaper or Space changed. Pairing has paused to preserve your selection."
        }
    }
}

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

struct WallpaperRestoreResult {
    var restored = 0
    var preserved = 0
    var unavailable = 0
    var failed = 0
    var summary: String {
        func displays(_ count: Int) -> String { count == 1 ? "one display" : "\(count) displays" }
        var parts: [String] = []
        if restored > 0 { parts.append("Restored wallpaper on \(displays(restored)).") }
        if preserved > 0 { parts.append("Kept newer wallpaper on \(displays(preserved)).") }
        if unavailable > 0 { parts.append("Reconnect \(displays(unavailable)) and retry.") }
        if failed > 0 { parts.append("Couldn’t restore \(displays(failed)). Try again.") }
        if parts.isEmpty { return "No previous wallpaper to restore." }
        return parts.joined(separator: " ")
    }
}

/// Two rotating slots and one restoration copy per display. Never replace
/// a desktop that changed while waiting for the saver or encoding the PNG.
final class WallpaperInstallation {
    let root: URL
    private let desktop: WallpaperDesktopAccess
    private var originals: [UInt32: WallpaperDesktopImage] = [:]
    private var owned: [UInt32: URL] = [:]
    private var baseline: [UInt32: URL] = [:]
    var canRestore: Bool { !originals.isEmpty }
    init(root: URL, desktop: WallpaperDesktopAccess) { self.root = root; self.desktop = desktop }

    func arm(displays: [UInt32]) {
        baseline.removeAll()
        for display in displays { baseline[display] = desktop.current(display: display)?.url }
    }

    func target(display: UInt32, automatic: Bool) throws -> URL {
        guard let url = desktop.current(display: display)?.url, url.isFileURL else { throw WallpaperError.desktopUnavailable }
        if let previous = owned[display], previous != url { throw WallpaperError.desktopChanged }
        if automatic && baseline[display] != url { throw WallpaperError.desktopChanged }
        return url
    }

    func apply(_ data: Data, display: UInt32, expecting expected: URL) throws {
        guard let current = desktop.current(display: display), current.url == expected,
              owned[display] == nil || owned[display] == expected else { throw WallpaperError.desktopChanged }
        var original = current
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let slots = (0...1).map { root.appendingPathComponent("display-\(display)-\($0).png") }
        if originals[display] == nil, slots.contains(current.url) {
            let backup = root.appendingPathComponent("restore-\(display).png")
            try Data(contentsOf: current.url).write(to: backup, options: .atomic)
            original = WallpaperDesktopImage(url: backup, options: current.options)
        }
        let url = slots[current.url == slots[1] ? 0 : 1]
        try data.write(to: url, options: .atomic)
        guard desktop.current(display: display)?.url == expected else { throw WallpaperError.desktopChanged }
        try desktop.set(WallpaperDesktopImage(url: url, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                                                                 .allowClipping: false]), display: display)
        if originals[display] == nil { originals[display] = original }
        owned[display] = url
        baseline[display] = url
    }

    func restore() -> WallpaperRestoreResult {
        var result = WallpaperRestoreResult()
        for (display, original) in originals {
            guard let current = desktop.current(display: display) else { result.unavailable += 1; continue }
            if current.url == owned[display] {
                do { try desktop.set(original, display: display); result.restored += 1 }
                catch { result.failed += 1; continue }
            } else {
                result.preserved += 1
            }
            originals.removeValue(forKey: display)
            owned.removeValue(forKey: display)
            baseline.removeValue(forKey: display)
        }
        return result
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
    private let completion: (Error?) -> Void
    private let pixels: CGSize
    private let layer: CALayer
    private var window: NSWindow?
    private var timer: Timer?
    private var started = 0.0
    private(set) var finished = false
    var isAnimating: Bool { timer != nil && settlingUntil == nil }
    init(renderer: WallpaperRenderer, size: CGSize, scale: CGFloat, duration: Double,
         layer: CALayer, window: NSWindow? = nil,
         output: Output, completion: @escaping (Error?) -> Void) {
        self.renderer = renderer; self.curve = WallpaperSlowdown(duration: duration)
        self.layer = layer; self.window = window; self.output = output; self.completion = completion
        pixels = DiagonalsScene.renderSize(size, scale: scale)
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
            if now >= settlingUntil { cancel(); completion(nil) }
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
        guard window != nil else { cancel(); completion(nil); return }
        // Keep the exact final image visible while macOS picks up the new file.
        settlingUntil = now + 0.25
        if scheduled {
            let timer = Timer(timeInterval: 0.25, repeats: false) { [weak self] _ in
                guard let self, !self.finished else { return }
                self.cancel(); self.completion(nil)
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
        cancelTransitions()
        installation.arm(displays: enabled ? NSScreen.screens.compactMap(WallpaperTransport.displayID) : [])
        pairing.setEnabled(enabled)
        statusChanged?(enabled ? "Pairing on for Diagonals while this app runs. Start a new screen-saver session."
                               : "Pairing off. Your current wallpaper stays in place.")
    }
    private func invalidateSessions() {
        let interrupted = !transitions.isEmpty
        cancelTransitions(); pairing.setEnabled(enabled)
        previewTransition?.cancel(); previewWindow?.close()
        if enabled { statusChanged?("Display, Space or session changed. Waiting for a new Diagonals session.") }
        else if interrupted { statusChanged?("The desktop changed. The transition stopped.") }
    }
    @objc private func receive(_ notification: Notification) {
        guard enabled, let message = WallpaperMessage.decode(notification.object),
              SystemWallpaperDesktop.screen(message.display) != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let grant = pairing.begin(message, now: now) {
            transitions.removeValue(forKey: message.display)?.cancel()
            WallpaperTransport.post(grant)
            statusChanged?("Diagonals connected. Waiting for the screen saver to finish.")
        } else if let checkpoint = pairing.finish(message, now: now) {
            showOnDesktop(checkpoint, display: message.display, automatic: true)
        }
    }
    func showOnDesktop(_ checkpoint: WallpaperCheckpoint, display: UInt32, automatic: Bool = false) {
        guard let screen = SystemWallpaperDesktop.screen(display), let renderer = WallpaperRenderers.make(checkpoint) else {
            statusChanged?("The display or artwork is unavailable.")
            return
        }
        transitions.removeValue(forKey: display)?.cancel()
        let target: URL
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
        window.title = "Diagonals — transition preview (wallpaper unchanged)"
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
