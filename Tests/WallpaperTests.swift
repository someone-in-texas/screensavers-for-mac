import AppKit
import Metal

/// An isolated channel exercises the native lifecycle without pretending to
/// be a system host or involving an installed app.
private final class WallpaperTestView: SceneSaverView {
    var testChannel: Notification.Name?
    override var wallpaperChannel: Notification.Name? { testChannel }
}

private final class MockWallpaperDesktop: WallpaperDesktopAccess {
    var images: [UInt32: WallpaperDesktopImage] = [:]
    var calls = 0
    var fail = false
    func current(display: UInt32) -> WallpaperDesktopImage? { images[display] }
    func set(_ image: WallpaperDesktopImage, display: UInt32) throws {
        calls += 1
        if fail { throw WallpaperError.imageFailed }
        images[display] = image
    }
}

private extension WallpaperInstallation {
    func apply(_ image: CGImage, display: UInt32) throws {
        let expected = try target(display: display, automatic: false)
        try apply(WallpaperPNG.encode(image), display: display, expecting: expected)
    }
}

func runWallpaperTests() {
    print("Wallpaper: opt-in, state, rendering, transition and storage")
    let scene = DiagonalsScene(), size = CGSize(width: 320, height: 180)
    var settings = SaverSettings(); settings.diagonals.speed = 1
    scene.apply(settings); scene.start()
    let context = bitmap(width: 320, height: 180)!
    scene.draw(in: context, size: size, time: 1, date: Date())
    scene.draw(in: context, size: size, time: 1.1, date: Date())
    let checkpoint = scene.wallpaperCheckpoint()!, elapsed = scene.elapsed
    let original = context.makeImage()!.dataProvider!.data! as Data
    expect(checkpoint.isValid, "Diagonals exports valid immutable state")
    let renderer = WallpaperRenderers.make(checkpoint)!
    let captured = renderer.image(size: size, offset: 0)!.dataProvider!.data! as Data
    expect(original == captured, "handoff starts at pixel-identical final saver frame")
    expect(scene.elapsed == elapsed, "snapshot does not advance source clock")
    scene.stop()
    expect(renderer.image(size: size, offset: 0)!.dataProvider!.data! as Data == captured, "handoff survives source cleanup")
    expect(renderer.image(size: size, offset: 0.5)!.dataProvider!.data! as Data != captured || MTLCreateSystemDefaultDevice() == nil, "slowdown advances actual Metal artwork")
    renderer.stop()

    let curve = WallpaperSlowdown(duration: 1.5)
    near(curve.offset(at: 0), 0, "slowdown has no initial jump")
    near(curve.offset(at: 1.5), 0.5, "integrated slowdown reaches exact final time")
    near(curve.offset(at: 100), 0.5, "frozen time never advances")
    let deltas = (0..<15).map { curve.offset(at: Double($0+1)/10) - curve.offset(at: Double($0)/10) }
    expect(zip(deltas, deltas.dropFirst()).allSatisfy { $0 > $1 && $1 > 0 }, "velocity decreases continuously to zero")
    expect(WallpaperSlowdown(duration: 0).offset(at: 4) == 0, "direct freeze has no extra animation")
    expect(curve.offset(at: -.infinity) == 0, "invalid time does not enter renderer")

    var policy = WallpaperPairing()
    let session = UUID()
    let begin = WallpaperMessage(action: .begin, kind: .diagonals, session: session, display: 1, time: 100)
    expect(!policy.enabled && policy.begin(begin, now: 100) == nil, "pairing is off by default")
    policy.setEnabled(true, now: 100)
    let grant = policy.begin(begin, now: 100.1)!
    var finish = WallpaperMessage(action: .finish, kind: .diagonals, session: session, display: 1, time: 102, grant: grant.grant, checkpoint: checkpoint)
    expect(policy.finish(finish, now: 102.1) == checkpoint, "matching enabled session accepted")
    expect(policy.finish(finish, now: 102.2) == nil, "duplicate completion cannot overwrite wallpaper")
    expect(policy.begin(begin, now: 100.1) == nil, "duplicate start cannot revive session")
    let second = WallpaperMessage(action: .begin, kind: .diagonals, session: UUID(), display: 1, time: 103)
    let secondGrant = policy.begin(second, now: 103.1)!
    expect(grant.grant != secondGrant.grant, "each handoff receives a distinct grant")
    var replay = WallpaperMessage(action: .finish, kind: .diagonals, session: second.session, display: 1, time: 104, grant: grant.grant, checkpoint: checkpoint)
    expect(policy.finish(replay, now: 104) == nil, "previous grant cannot authorize a different session")
    replay.grant = nil
    expect(WallpaperMessage.decode(replay.encoded) == nil, "finish requires a grant")
    var malformed = begin
    malformed.checkpoint = checkpoint
    expect(WallpaperMessage.decode(malformed.encoded) == nil, "begin cannot contain artwork")
    let early = WallpaperMessage(action: .finish, kind: .diagonals, session: second.session, display: 1, time: 103, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(early, now: 104) == nil, "completion predating the grant is invalid")
    finish = WallpaperMessage(action: .finish, kind: .diagonals, session: session, display: 1, time: 104, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(finish, now: 104) == nil, "old session rejected after a new saver starts")
    var validFinish = WallpaperMessage(action: .finish, kind: .diagonals, session: second.session, display: 1, time: 104, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(validFinish, now: 110) == nil, "delayed delivery does not change desktop")
    policy.setEnabled(false)
    expect(policy.finish(validFinish, now: 104) == nil, "disable cancels outstanding grants")
    policy.setEnabled(true, now: 103)
    expect(policy.begin(begin, now: 103) == nil, "queued start from before opt-in rejected")
    _ = policy.begin(second, now: 103)
    expect(policy.finish(validFinish, now: 104) == nil, "re-enable does not accept previous generation")
    expect(policy.begin(WallpaperMessage(action: .begin, kind: .diagonals, session: UUID(), display: 2, time: 200), now: 199) == nil, "future message rejected")
    expect(WallpaperMessage.decode(validFinish.encoded)?.checkpoint == checkpoint, "bounded transport round trip")
    validFinish.version = 2
    expect(WallpaperMessage.decode(validFinish.encoded) == nil, "future protocol rejected")
    expect(WallpaperMessage.decode(String(repeating: "x", count: WallpaperMessage.maximumBytes + 1)) == nil, "oversized notification rejected")
    expect(WallpaperMessage.decode("{}") == nil, "malformed notification rejected")
    expect(!WallpaperCheckpoint(kind: "cityDrift", state: checkpoint.state).isValid, "unsupported scenes cannot enter wallpaper path")
    let bad = DiagonalWallpaperState(settings: settings.diagonals, elapsed: -1)
    expect(!WallpaperCheckpoint(kind: "diagonals", state: try! JSONEncoder().encode(bad)).isValid, "invalid active time rejected")

    expect(!WallpaperCheckpoint(kind: "diagonals", state: Data(#"{"settings":{},"elapsed":0}"#.utf8)).isValid, "partial settings cannot silently recover in a handoff")
    let wrong = WallpaperMessage(action: .begin, kind: .cityDrift, session: UUID(), display: 1, time: 105)
    expect(WallpaperMessage.decode(wrong.encoded) == nil && policy.begin(wrong, now: 105) == nil, "unsupported sources cannot request a grant")
    let fresh = WallpaperMessage(action: .begin, kind: .diagonals, session: UUID(), display: 1, time: 106)
    let freshGrant = policy.begin(fresh, now: 106)!
    let mismatch = WallpaperMessage(action: .finish, kind: .dapple, session: fresh.session, display: 1, time: 107, grant: freshGrant.grant, checkpoint: checkpoint)
    expect(WallpaperMessage.decode(mismatch.encoded) == nil && policy.finish(mismatch, now: 107) == nil, "a grant and its artwork must name the same saver")
    policy.supersede(display: 1, now: 107)
    let pending = WallpaperMessage(action: .finish, kind: .diagonals, session: fresh.session, display: 1, time: 108, grant: freshGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(pending, now: 108) == nil, "an outstanding saver cannot supersede Set Wallpaper")
    let queued = WallpaperMessage(action: .begin, kind: .diagonals, session: UUID(), display: 1, time: 106.5)
    expect(policy.begin(queued, now: 108) == nil, "a queued start cannot supersede Set Wallpaper")

    var committed: [Data] = [], completions = 0
    let transition = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 1.5, layer: CALayer(), output: .still { committed.append($0.dataProvider!.data! as Data) }, completion: { error in
            expect(error == nil, "transition completes without error"); completions += 1
        })
    transition.start(now: 10, scheduled: false)
    transition.tick(now: 10.4); expect(committed.isEmpty, "desktop not changed during slowdown")
    transition.tick(now: 11.5)
    let expected = WallpaperRenderers.make(checkpoint)!.image(size: size, offset: 0.5)!.dataProvider!.data! as Data
    expect(committed == [expected] && completions == 1 && transition.finished && !transition.isAnimating, "exact terminal frame committed once and animation released")
    transition.tick(now: 1000)
    expect(committed.count == 1, "no desktop work after freeze")
    let direct = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0, layer: CALayer(), output: .still { expect($0.dataProvider!.data! as Data == captured, "direct fallback is exact last saver frame") }, completion: { _ in })
    direct.start(now: 10, scheduled: false)
    expect(direct.finished, "direct fallback stops immediately")
    let overlay = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    overlay.isReleasedWhenClosed = false
    var overlayCommits = 0, overlayCompletions = 0
    let native = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 1.5, layer: CALayer(), window: overlay, output: .still { _ in overlayCommits += 1 }, completion: { _ in overlayCompletions += 1 })
    native.start(now: 10, scheduled: false); native.tick(now: 11.5)
    expect(overlayCommits == 1 && !native.finished, "desktop overlay holds the final still during API settling")
    native.tick(now: 11.8)
    expect(native.finished && overlayCompletions == 1, "native overlay closes after settling")
    var confirmed = false, confirmations = 0
    let delayed = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0, layer: CALayer(), output: .still { _ in }, confirmed: { confirmed },
        completion: { error in expect(error == nil, "the delayed OS readback succeeded"); confirmations += 1 })
    delayed.start(now: 10, scheduled: false); delayed.tick(now: 10.1)
    expect(!delayed.finished && confirmations == 0, "the old URL is not confirmation of a new desktop")
    confirmed = true; delayed.tick(now: 10.2)
    expect(delayed.finished && confirmations == 1, "direct freeze waits for AppKit to acknowledge the image")
    var timeout: Error?
    let unconfirmed = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0, layer: CALayer(), output: .still { _ in }, confirmed: { false }, completion: { timeout = $0 })
    unconfirmed.start(now: 20, scheduled: false); unconfirmed.tick(now: 23.1)
    expect(unconfirmed.finished && timeout as? WallpaperError == .unconfirmed, "an unconfirmed change times out without a permanent timer")
    let timed = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0.05, layer: CALayer(), output: .still { _ in }, completion: { _ in })
    timed.start()
    let deadline = Date().addingTimeInterval(2)
    while !timed.finished && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    expect(timed.finished && !timed.isAnimating, "scheduled AppKit timer stops after freeze")
    var failed = false
    let failure = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0, layer: CALayer(), output: .still { _ in throw WallpaperError.imageFailed }, completion: { failed = $0 != nil })
    failure.start(now: 10)
    expect(failed && failure.finished && !failure.isAnimating, "failure leaves no running timer")
    let cancelled = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 1.5, layer: CALayer(), output: .still { _ in expect(false, "cancel must not set wallpaper") }, completion: { _ in })
    cancelled.start(now: 10, scheduled: false); cancelled.cancel(); cancelled.tick(now: 15)
    expect(cancelled.finished, "disable/sleep/new-session cancellation prevents commit")
    var pngCommits = 0
    let cancelledPNG = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 1,
        duration: 0, layer: CALayer(), output: .png { _ in
            expect(false, "cancelled encoder cannot set wallpaper")
        }, completion: { _ in expect(false, "cancelled encoder cannot complete late") })
    cancelledPNG.start()
    cancelledPNG.cancel()
    let png = WallpaperTransition(renderer: WallpaperRenderers.make(checkpoint)!, size: size, scale: 2,
        duration: 0, layer: CALayer(), output: .png { data in
            expect(Thread.isMainThread, "desktop update returns to main thread")
            let rep = NSBitmapImageRep(data: data)
            expect(rep?.pixelsWide == 640 && rep?.pixelsHigh == 360, "PNG respects selected backing scale")
            pngCommits += 1
        }, completion: { error in expect(error == nil, "background encoding succeeds") })
    png.start()
    expect(!png.isAnimating && pngCommits == 0, "direct freeze queues PNG work without a repeating timer")
    let pngDeadline = Date().addingTimeInterval(3)
    while !png.finished && Date() < pngDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    expect(png.finished && pngCommits == 1 && cancelledPNG.finished, "only the current encoder commits")
    let long = WallpaperSlowdown(duration: WallpaperController.Motion.long.duration)
    near(long.offset(at: 3), 1, "three-second slowdown travels one second at original speed")
    expect(WallpaperController.Motion.freeze.duration == 0, "instant mode does not animate")
    settings.diagonals.reducedMotion = true; scene.apply(settings)
    expect(!WallpaperRenderers.make(scene.wallpaperCheckpoint()!)!.allowsMotion, "reduced motion uses direct freeze")

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("wallpaper-tests-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let desktop = MockWallpaperDesktop()
    let previous = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/original.png"),
                                         options: [.allowClipping: true, .fillColor: NSColor.systemBlue])
    desktop.images[1] = previous; desktop.images[2] = previous
    let installation = WallpaperInstallation(root: root, desktop: desktop)
    expect(!FileManager.default.fileExists(atPath: root.path), "no filesystem writes until explicit apply")
    let image = context.makeImage()!
    let replacement = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/changed.png"), options: [:])
    installation.arm(displays: [1, 2])
    let target = try! installation.target(display: 1, automatic: true)
    desktop.images[1] = replacement
    expect((try? installation.target(display: 1, automatic: true)) == nil, "manual choice before first handoff is protected")
    do {
        try installation.apply(WallpaperPNG.encode(image), display: 1, expecting: target)
        expect(false, "selection changed during encoding")
    } catch { expect(desktop.calls == 0, "late PNG cannot replace a new desktop") }
    expect((try? installation.target(display: 3, automatic: false)) == nil, "missing restore source prevents apply")
    desktop.images[3] = previous
    expect((try? installation.target(display: 3, automatic: true)) == nil, "new display requires a fresh opt-in")
    desktop.images[1] = previous
    for _ in 0..<5 { try! installation.apply(image, display: 1) }
    expect(installation.confirmed(display: 1) && desktop.images[1]?.options[.fillColor] as? NSColor == NSColor.systemBlue, "explicit fill color survives an asynchronous readback")
    expect((try! FileManager.default.contentsOfDirectory(atPath: root.path)).count == 2, "wallpaper snapshots use bounded storage")
    expect((try? installation.target(display: 1, automatic: true)) == desktop.images[1], "automatic updates follow owned slots")
    expect(NSImage(contentsOf: desktop.images[1]!.url) != nil, "real encoded wallpaper PNG is readable")
    try! installation.apply(image, display: 2)
    let custom = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/user-choice.png"), options: [:])
    let managed = desktop.images[2]
    desktop.images[2] = custom
    expect((try? installation.target(display: 2, automatic: true)) == nil, "manual choice stops automatic pairing")
    let result = installation.restore()
    expect(result.restored == 1 && result.preserved == 1, "restore reports newer manual choices")
    expect(desktop.images[1]!.url == previous.url && desktop.images[1]!.options[.allowClipping] as? Bool == true, "restore preserves previous image and options")
    expect(desktop.images[2]!.url == custom.url, "restore does not overwrite intervening user choice")
    expect(installation.canRestore, "a different Space does not discard its neighbor's restore state")
    desktop.images[2] = managed
    expect(installation.restore().restored == 1 && !installation.canRestore, "return to original Space can still restore")
    desktop.fail = true
    do { try installation.apply(image, display: 1); expect(false, "API failure must surface") }
    catch { expect(!installation.canRestore && desktop.images[1]!.url == previous.url, "failed apply preserves previous wallpaper") }
    desktop.fail = false
    try! installation.apply(image, display: 1)
    desktop.fail = true
    expect(installation.restore().failed == 1 && installation.canRestore, "setter failure keeps restore available")
    desktop.fail = false
    expect(installation.restore().restored == 1 && !installation.canRestore, "restore retry succeeds")
    try! installation.apply(image, display: 1)
    let installationImage = desktop.images[1]!.url
    let previousRunImage = try! Data(contentsOf: desktop.images[1]!.url)
    let restarted = WallpaperInstallation(root: root, desktop: desktop)
    let changed = bitmap(width: 320, height: 180)!
    changed.setFillColor(NSColor.red.cgColor); changed.fill(CGRect(origin: .zero, size: size))
    for _ in 0..<4 { try! restarted.apply(changed.makeImage()!, display: 1) }
    let disconnected = desktop.images.removeValue(forKey: 1)
    expect(restarted.restore().unavailable == 1, "restore reports disconnected devices")
    expect(restarted.canRestore, "disconnected display retains its restoration record")
    desktop.images[1] = disconnected
    expect(restarted.restore().restored == 1, "reconnected display restores")
    expect((try! Data(contentsOf: desktop.images[1]!.url)) == previousRunImage, "restoration survives reuse of a previous app run's image slots")
    expect(desktop.images[1]?.url == installationImage, "relaunch preserves the previous managed URL")

    let interrupted = WallpaperInstallation(root: root, desktop: desktop)
    desktop.images[1] = previous
    interrupted.arm(displays: [1])
    let expectedImage = try! interrupted.target(display: 1, automatic: true)
    desktop.images[1] = WallpaperDesktopImage(url: previous.url, options: [.allowClipping: false, .fillColor: NSColor.systemBlue])
    expect((try? interrupted.target(display: 1, automatic: true)) == nil, "clipping-only changes pause automatic handoff")
    expect((try? interrupted.apply(Data([1]), display: 1, expecting: expectedImage)) == nil, "old target cannot overwrite changed desktop options")
    desktop.images[1] = previous
    try! interrupted.apply(image, display: 1)
    let spaceA = desktop.images[1]!
    let spaceAData = try! Data(contentsOf: spaceA.url)
    desktop.images[1] = WallpaperDesktopImage(url: spaceA.url, options: [.imageScaling: NSImageScaling.scaleNone.rawValue])
    expect((try? interrupted.target(display: 1, automatic: true)) == nil, "changed scaling on app image is preserved")
    expect(interrupted.restore().preserved == 1 && interrupted.canRestore, "restore does not clobber a scaling edit")
    interrupted.interrupt()
    desktop.images[1] = custom
    for _ in 0..<4 { try! interrupted.apply(changed.makeImage()!, display: 1) }
    let spaceB = desktop.images[1]!
    expect(spaceA.url != spaceB.url && (try? Data(contentsOf: spaceA.url)) == spaceAData, "Space B leaves Space A's backing file intact")
    expect(interrupted.restore().restored == 1 && desktop.images[1] == custom && interrupted.canRestore, "restore Space B independently")
    desktop.images[1] = spaceA
    expect(interrupted.restore().restored == 1 && desktop.images[1] == previous && !interrupted.canRestore, "restore Space A independently")
    desktop.images[1] = custom
    let relaunched = WallpaperInstallation(root: root, desktop: desktop)
    for _ in 0..<4 { try! relaunched.apply(changed.makeImage()!, display: 1) }
    expect((try? Data(contentsOf: spaceA.url)) == spaceAData, "launching in another Space cannot change a prior Space's image")
    relaunched.arm(displays: [1])
    try! relaunched.apply(image, display: 3)
    expect((try? relaunched.target(display: 3, automatic: true)) == nil, "manual Set on a new display does not opt it in")
    let armed = try! relaunched.target(display: 1, automatic: true)
    try! Data("Intervening user edit".utf8).write(to: armed.url, options: .atomic)
    desktop.images[1] = WallpaperDesktopImage(url: armed.url, options: armed.options)
    expect((try? relaunched.target(display: 1, automatic: true)) == nil, "file replacement at the same URL pauses pairing")
    expect(relaunched.restore().preserved == 1, "a user-modified file is not replaced during restore")
    let capped = WallpaperInstallation(root: root, desktop: desktop, byteLimit: 1)
    let calls = desktop.calls
    do { try capped.apply(image, display: 1); expect(false, "storage budget must be enforced") }
    catch { expect(error as? WallpaperError == .storageFull && desktop.calls == calls, "full storage protects existing files and desktop") }

    testWallpaperController(checkpoint, root: root)
    print("Wallpaper: tests completed using temporary images and a mock desktop API.")
}

private func testWallpaperController(_ checkpoint: WallpaperCheckpoint, root: URL) {
    guard let screen = NSScreen.screens.first, let display = WallpaperTransport.displayID(screen) else {
        expect(false, "native controller test requires the AppKit test display"); return
    }
    let desktop = MockWallpaperDesktop()
    let original = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/start.jpg"), options: [:])
    desktop.images[display] = original
    let channel = Notification.Name("wallpaper-controller-test-\(UUID())")
    var settingsOpen = false
    let controller = WallpaperController(installation: .init(root: root, desktop: desktop), notificationName: channel,
                                         settingsRunning: { settingsOpen })
    defer { controller.stop() }
    var connected = 0
    var skipped = 0
    controller.statusChanged = { message in
        if message.contains("connected.") { connected += 1 }
        if message.contains("Quit System Settings") { skipped += 1 }
    }
    func waitUntil(_ condition: () -> Bool, seconds: TimeInterval = 5) {
        let until = Date().addingTimeInterval(seconds)
        repeat { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) } while !condition() && Date() < until
    }
    let source = DiagonalsScene()
    source.start(); defer { source.stop() }
    controller.motion = .freeze
    expect(!controller.enabled && !controller.hasPendingWork, "new controller starts disabled and idle")
    let off = WallpaperPublisher(kind: .diagonals, display: display, notificationName: channel)
    waitUntil({ false }, seconds: 0.1)
    off.finish(source: source)
    expect(connected == 0 && desktop.calls == 0, "no grants or desktop changes without opting in")
    controller.setEnabled(true)
    let suite = "wallpaper-native-test-" + UUID().uuidString
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let store = SettingsStore(.dapple, defaults: UserDefaults(suiteName: suite))
    let frame = CGRect(origin: screen.frame.origin, size: CGSize(width: 320, height: 200))
    let host = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
    host.isReleasedWhenClosed = false
    defer { host.close() }
    func hostView(preview: Bool) -> WallpaperTestView {
        let view = WallpaperTestView(frame: CGRect(origin: .zero, size: frame.size), isPreview: preview,
                                     kind: .dapple, scene: DappleScene(seed: 12), settingsStore: store)!
        view.testChannel = channel
        host.contentView = view
        view.startAnimation(); view.animateOneFrame()
        return view
    }
    expect(!WallpaperPublisher.isSystemHost, "tests cannot reach production pairing")
    let preview = hostView(preview: true)
    waitUntil({ false }, seconds: 0.12)
    preview.stopAnimation()
    expect(connected == 0 && desktop.calls == 0, "native Settings previews never request a grant")
    settingsOpen = true
    let settingsPreview = hostView(preview: false)
    waitUntil { skipped == 1 }
    expect(skipped == 1 && connected == 0 && controller.enabled, "a non-preview Settings host never gets a grant")
    settingsOpen = false
    settingsPreview.stopAnimation()
    waitUntil({ false }, seconds: 0.15)
    expect(desktop.calls == 0 && !controller.hasPendingWork, "closing Settings before preview teardown cannot change the desktop")
    let interrupted = hostView(preview: false)
    waitUntil { connected == 1 }
    waitUntil({ false }, seconds: 0.1)
    settingsOpen = true
    interrupted.stopAnimation()
    waitUntil { skipped == 2 }
    expect(skipped == 2 && desktop.calls == 0 && !controller.hasPendingWork, "opening Settings during a session blocks its finish")
    settingsOpen = false
    connected = 0
    let old = hostView(preview: false)
    waitUntil { connected == 1 }
    expect(connected == 1, "controller receives a real publisher request")
    controller.showOnDesktop(checkpoint, display: display)
    waitUntil { !controller.hasPendingWork }
    let manual = desktop.images[display]
    expect(desktop.calls == 1 && manual != original, "manual Set committed once")
    old.stopAnimation()
    waitUntil({ false }, seconds: 0.3)
    expect(desktop.calls == 1 && desktop.images[display] == manual && !controller.hasPendingWork, "older saver finish leaves manual Set intact")
    let next = hostView(preview: false)
    waitUntil { connected == 2 }
    waitUntil({ false }, seconds: 0.1)
    next.stopAnimation(); next.stopAnimation()
    waitUntil { desktop.calls == 2 && !controller.hasPendingWork }
    expect(desktop.calls == 2 && desktop.images[display] != manual, "a genuinely new session can update the display")
    controller.showOnDesktop(checkpoint, display: display)
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    waitUntil({ false }, seconds: 0.25)
    expect(desktop.calls == 2 && !controller.enabled && !controller.hasPendingWork, "Space change cancels pending PNG and requires opt-in")
    controller.restore()
    expect(desktop.calls == 3 && desktop.images[display] == original && !controller.canRestore, "controller restores the original after successive updates")
    // These are process-local notifications. No physical display, sleep or
    // user-session setting is changed by the test.
    let workspace = NSWorkspace.shared.notificationCenter
    for (center, event) in [(workspace, NSWorkspace.willSleepNotification),
                            (workspace, NSWorkspace.sessionDidResignActiveNotification),
                            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification)] {
        controller.setEnabled(true)
        controller.showOnDesktop(checkpoint, display: display)
        expect(controller.enabled && controller.hasPendingWork, "handoff pending before \(event.rawValue)")
        center.post(name: event, object: nil)
        waitUntil({ false }, seconds: 0.12)
        expect(!controller.enabled && !controller.hasPendingWork && desktop.calls == 3 && desktop.images[display] == original,
               "\(event.rawValue) cancels outstanding work without touching the desktop")
    }
    controller.setEnabled(true)
    controller.showOnDesktop(checkpoint, display: display)
    controller.stop()
    waitUntil({ false }, seconds: 0.15)
    expect(!controller.enabled && !controller.hasPendingWork && desktop.calls == 3, "quit during encoding prevents late commit")
}
