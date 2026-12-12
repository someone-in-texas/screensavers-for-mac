import AppKit
import Metal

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
    let begin = WallpaperMessage(action: .begin, session: session, display: 1, time: 100)
    expect(!policy.enabled && policy.begin(begin, now: 100) == nil, "pairing is off by default")
    policy.setEnabled(true, now: 100)
    let grant = policy.begin(begin, now: 100.1)!
    var finish = WallpaperMessage(action: .finish, session: session, display: 1, time: 102, grant: grant.grant, checkpoint: checkpoint)
    expect(policy.finish(finish, now: 102.1) == checkpoint, "matching enabled session accepted")
    expect(policy.finish(finish, now: 102.2) == nil, "duplicate completion cannot overwrite wallpaper")
    expect(policy.begin(begin, now: 100.1) == nil, "duplicate start cannot revive session")
    let second = WallpaperMessage(action: .begin, session: UUID(), display: 1, time: 103)
    let secondGrant = policy.begin(second, now: 103.1)!
    expect(grant.grant != secondGrant.grant, "each handoff receives a distinct grant")
    var replay = WallpaperMessage(action: .finish, session: second.session, display: 1, time: 104, grant: grant.grant, checkpoint: checkpoint)
    expect(policy.finish(replay, now: 104) == nil, "previous grant cannot authorize a different session")
    replay.grant = nil
    expect(WallpaperMessage.decode(replay.encoded) == nil, "finish requires a grant")
    var malformed = begin
    malformed.checkpoint = checkpoint
    expect(WallpaperMessage.decode(malformed.encoded) == nil, "begin cannot contain artwork")
    let early = WallpaperMessage(action: .finish, session: second.session, display: 1, time: 103, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(early, now: 104) == nil, "completion predating the grant is invalid")
    finish = WallpaperMessage(action: .finish, session: session, display: 1, time: 104, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(finish, now: 104) == nil, "old session rejected after a new saver starts")
    var validFinish = WallpaperMessage(action: .finish, session: second.session, display: 1, time: 104, grant: secondGrant.grant, checkpoint: checkpoint)
    expect(policy.finish(validFinish, now: 110) == nil, "delayed delivery does not change desktop")
    policy.setEnabled(false)
    expect(policy.finish(validFinish, now: 104) == nil, "disable cancels outstanding grants")
    policy.setEnabled(true, now: 103)
    expect(policy.begin(begin, now: 103) == nil, "queued start from before opt-in rejected")
    _ = policy.begin(second, now: 103)
    expect(policy.finish(validFinish, now: 104) == nil, "re-enable does not accept previous generation")
    expect(policy.begin(WallpaperMessage(action: .begin, session: UUID(), display: 2, time: 200), now: 199) == nil, "future message rejected")
    expect(WallpaperMessage.decode(validFinish.encoded)?.checkpoint == checkpoint, "bounded transport round trip")
    validFinish.version = 2
    expect(WallpaperMessage.decode(validFinish.encoded) == nil, "future protocol rejected")
    expect(WallpaperMessage.decode(String(repeating: "x", count: WallpaperMessage.maximumBytes + 1)) == nil, "oversized notification rejected")
    expect(WallpaperMessage.decode("{}") == nil, "malformed notification rejected")
    expect(!WallpaperCheckpoint(kind: "cityDrift", state: checkpoint.state).isValid, "unsupported scenes cannot enter wallpaper path")
    let bad = DiagonalWallpaperState(settings: settings.diagonals, elapsed: -1)
    expect(!WallpaperCheckpoint(kind: "diagonals", state: try! JSONEncoder().encode(bad)).isValid, "invalid active time rejected")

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
    let previous = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/original.png"), options: [.allowClipping: true])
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
    expect((try! FileManager.default.contentsOfDirectory(atPath: root.path)).count == 2, "wallpaper snapshots use bounded storage")
    expect((try? installation.target(display: 1, automatic: true)) == desktop.images[1]?.url, "automatic updates follow owned slots")
    expect(NSImage(contentsOf: desktop.images[1]!.url) != nil, "real encoded wallpaper PNG is readable")
    try! installation.apply(image, display: 2)
    let custom = WallpaperDesktopImage(url: URL(fileURLWithPath: "/fixture/user-choice.png"), options: [:])
    desktop.images[2] = custom
    do { try installation.apply(image, display: 2); expect(false, "manual selection should stop pairing") }
    catch { expect(true, "manual wallpaper choice preserved") }
    let result = installation.restore()
    expect(result.restored == 1 && result.preserved == 1, "restore reports newer manual choices")
    expect(desktop.images[1]!.url == previous.url && desktop.images[1]!.options[.allowClipping] as? Bool == true, "restore preserves previous image and options")
    expect(desktop.images[2]!.url == custom.url, "restore does not overwrite intervening user choice")
    expect(!installation.canRestore, "restore clears session ownership")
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
    let displayFiles = (try! FileManager.default.contentsOfDirectory(atPath: root.path)).filter { $0.hasPrefix("display-1-") || $0 == "restore-1.png" }
    expect(displayFiles.count == 3, "restoration backup remains bounded")
    print("Wallpaper: tests completed using temporary images and a mock desktop API.")
}
