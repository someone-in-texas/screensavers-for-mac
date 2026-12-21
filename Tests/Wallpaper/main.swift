import AppKit
import Metal

setbuf(stdout, nil)
let app = NSApplication.shared
app.setActivationPolicy(.accessory); app.finishLaunching()
var checks = 0, failures = 0
func expect(_ value: @autoclosure () -> Bool, _ name: String) {
    checks += 1; if !value() { failures += 1; print("FAIL: \(name)") }
}
func near(_ a: Double, _ b: Double, _ name: String) { expect(abs(a-b) < 0.00001, name) }

// Separate-process integration on a unique notification channel. This cannot
// reach a real companion, even if the maintainer enabled pairing in another app.
if let index = CommandLine.arguments.firstIndex(of: "--publisher") {
    let name = Notification.Name(CommandLine.arguments[index+1])
    let pairs = wallpaperKinds.enumerated().map { index, kind in
        (WallpaperPublisher(kind: kind, display: UInt32(index + 1), notificationName: name),
         wallpaperFixture(kind, size: CGSize(width: 640, height: 180)).source)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    for (publisher, scene) in pairs {
        publisher.finish(source: scene)
        publisher.finish(source: scene)
        scene.stop()
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    exit(0)
}

runWallpaperTests()
runArtworkTests()
// Review the renderer and slowdown using generated artwork only.
let gallery = URL(fileURLWithPath: "build/smoke/wallpaper", isDirectory: true)
try FileManager.default.createDirectory(at: gallery, withIntermediateDirectories: true)
for kind in wallpaperKinds {
    let source = wallpaperFixture(kind, size: CGSize(width: 640, height: 400)).source
    guard let checkpoint = source.wallpaperCheckpoint() else {
        expect(false, "Missing \(kind.title) gallery checkpoint"); continue
    }
    source.stop()
    for (label, size) in [("wide", CGSize(width: 1200, height: 750)), ("portrait", CGSize(width: 600, height: 1000)), ("small", CGSize(width: 280, height: 180))] {
        let prefix = "\(kind.rawValue)-\(label)"
        let renderer = WallpaperRenderers.make(checkpoint)!
        for (name, time) in [("start", 0.0), ("slowing", 0.6), ("frozen", 1.5), ("later", 12.0)] {
            let image = renderer.image(size: size, offset: WallpaperSlowdown(duration: 1.5).offset(at: time))!
            let png = try WallpaperPNG.encode(image)
            try png.write(to: gallery.appendingPathComponent("\(prefix)-\(name).png"))
        }
        let frozen = try Data(contentsOf: gallery.appendingPathComponent("\(prefix)-frozen.png"))
        let later = try Data(contentsOf: gallery.appendingPathComponent("\(prefix)-later.png"))
        expect(frozen == later, "\(prefix) frozen PNG remains identical")
        renderer.stop()
    }
}
final class Receiver: NSObject {
    var policy = WallpaperPairing()
    var received: [SaverKind] = []
    let name = Notification.Name("wallpaper-test-\(UUID())")
    override init() {
        super.init(); policy.setEnabled(true)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(receive(_:)), name: name, object: nil, suspensionBehavior: .deliverImmediately)
    }
    @objc func receive(_ notification: Notification) {
        guard let message = WallpaperMessage.decode(notification.object) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let grant = policy.begin(message, now: now) { WallpaperTransport.post(grant, name: name) }
        if policy.finish(message, now: now) != nil { received.append(message.kind) }
    }
    deinit { DistributedNotificationCenter.default().removeObserver(self) }
}
let receiver = Receiver(), process = Process()
process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
process.arguments = ["--publisher", receiver.name.rawValue]
try process.run()
let deadline = Date().addingTimeInterval(12)
while Date() < deadline && (receiver.received.count < wallpaperKinds.count || process.isRunning) { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
expect(receiver.received.count == wallpaperKinds.count && Set(receiver.received) == Set(wallpaperKinds), "real separate-process begin/grant/finish once per saver, including 48 dots (received \(receiver.received))")
if process.isRunning { process.terminate() }
process.waitUntilExit()
expect(process.terminationStatus == 0, "publisher exits cleanly")
print("Wallpaper: \(checks) checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
