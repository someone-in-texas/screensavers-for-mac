import AppKit

/// Versioned, bounded state, never file paths or executable content. New scenes opt
/// in by supplying a checkpoint and a matching renderer in the collection app.
struct WallpaperCheckpoint: Codable, Equatable {
    var version = 1
    let kind: String
    let state: Data
    var isValid: Bool {
        version == 1 && kind == SaverKind.diagonals.rawValue && state.count <= 12_000 &&
        (try? JSONDecoder().decode(DiagonalWallpaperState.self, from: state))?.isValid == true
    }
}

protocol WallpaperSource: AnyObject {
    func wallpaperCheckpoint() -> WallpaperCheckpoint?
}

struct DiagonalWallpaperState: Codable, Equatable {
    let settings: DiagonalsSettings
    let elapsed: Double
    var isValid: Bool { elapsed.isFinite && (0...1_000_000_000).contains(elapsed) && settings == settings.sanitized() }
    var speed: Double { settings.motion == .still ? 0 : settings.speed * (settings.reducedMotion ? 0.15 : 1) }
}

/// Integral of velocity (1 - t/duration)^2. Starts at the saver velocity,
/// reaches zero smoothly, and is independent of timer frequency or missed frames.
struct WallpaperSlowdown {
    let duration: Double
    func offset(at time: Double) -> Double {
        guard duration.isFinite, duration > 0, time.isFinite else { return 0 }
        let u = min(1, max(0, time / duration))
        return duration * (u - u*u + u*u*u/3)
    }
    func finished(at time: Double) -> Bool { duration <= 0 || time >= duration }
}

struct WallpaperMessage: Codable {
    enum Action: String, Codable { case begin, grant, finish }
    var version = 1
    let action: Action
    let session: UUID
    let display: UInt32
    let time: Double
    var grant: UUID?
    var checkpoint: WallpaperCheckpoint?
    static let maximumBytes = 20_000
    var validPayload: Bool {
        switch action {
        case .begin: return grant == nil && checkpoint == nil
        case .grant: return grant != nil && checkpoint == nil
        case .finish: return grant != nil && checkpoint?.isValid == true
        }
    }
    static func decode(_ object: Any?) -> Self? {
        guard let string = object as? String, string.utf8.count <= maximumBytes,
              let value = try? JSONDecoder().decode(Self.self, from: Data(string.utf8)),
              value.version == 1, value.time.isFinite, value.time >= 0, value.display != 0,
              value.validPayload else { return nil }
        return value
    }
    var encoded: String? {
        guard let data = try? JSONEncoder().encode(self), data.count <= Self.maximumBytes else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// Pure acceptance policy shared by the app and tests. Grants are session-scoped,
/// not authentication: distributed notifications are observable by local apps.
struct WallpaperPairing {
    private(set) var enabled = false
    private var enabledAt = 0.0
    private var active: [UInt32: WallpaperMessage] = [:]
    private var newest: [UInt32: Double] = [:]
    mutating func setEnabled(_ value: Bool, now: Double = ProcessInfo.processInfo.systemUptime) {
        enabled = value; enabledAt = now; active.removeAll(); newest.removeAll()
    }
    mutating func begin(_ message: WallpaperMessage, now: Double) -> WallpaperMessage? {
        guard enabled, message.action == .begin, message.validPayload, message.time >= enabledAt, Self.fresh(message, now: now),
              message.time > (newest[message.display] ?? -1) else { return nil }
        newest[message.display] = message.time
        let grant = WallpaperMessage(action: .grant, session: message.session, display: message.display,
                                     time: now, grant: UUID())
        active[message.display] = grant
        return grant
    }
    mutating func finish(_ message: WallpaperMessage, now: Double) -> WallpaperCheckpoint? {
        guard enabled, message.action == .finish,
              Self.fresh(message, now: now), let start = active[message.display],
              message.session == start.session, message.grant == start.grant, message.time >= start.time,
              let checkpoint = message.checkpoint, checkpoint.isValid else { return nil }
        active.removeValue(forKey: message.display)
        return checkpoint
    }
    private static func fresh(_ message: WallpaperMessage, now: Double) -> Bool {
        message.version == 1 && message.display != 0 && message.time.isFinite &&
        now.isFinite && now >= message.time && now - message.time < 5
    }
}

enum WallpaperTransport {
    static let name = Notification.Name("com.someoneintexas.screensavers.wallpaper.prototype.v1")
    static func post(_ message: WallpaperMessage, name: Notification.Name = name) {
        guard let encoded = message.encoded else { return }
        // nil userInfo is intentional: sandboxed saver hosts cannot post dictionaries.
        DistributedNotificationCenter.default().postNotificationName(name, object: encoded,
                                                                      userInfo: nil, deliverImmediately: true)
    }
    static func displayID(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// Lives only during a real saver session. No image IO, wallpaper API, timers,
/// networking or persistent opt-in state is added to the saver process.
final class WallpaperPublisher: NSObject {
    private let session = UUID()
    private let began = ProcessInfo.processInfo.systemUptime
    private let display: UInt32
    private let notificationName: Notification.Name
    private var grant: UUID?
    private var finished = false
    static let isSystemHost: Bool = {
        ProcessInfo.processInfo.environment["SCREENSAVERS_DISABLE_WALLPAPER"] != "1" &&
        ["legacyScreenSaver", "ScreenSaverEngine"].contains(ProcessInfo.processInfo.processName)
    }()
    init(display: UInt32, notificationName: Notification.Name = WallpaperTransport.name) {
        self.display = display; self.notificationName = notificationName
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(receive(_:)),
            name: notificationName, object: nil, suspensionBehavior: .deliverImmediately)
        WallpaperTransport.post(WallpaperMessage(action: .begin, session: session, display: display,
                                                 time: began), name: notificationName)
    }
    @objc private func receive(_ notification: Notification) {
        guard !finished, grant == nil, let message = WallpaperMessage.decode(notification.object), message.action == .grant,
              message.time >= began, message.time <= ProcessInfo.processInfo.systemUptime,
              message.session == session, message.display == display else { return }
        grant = message.grant
    }
    func finish(source: WallpaperSource) {
        guard !finished else { return }; finished = true
        guard let grant, let checkpoint = source.wallpaperCheckpoint(), checkpoint.isValid else { return }
        WallpaperTransport.post(WallpaperMessage(action: .finish, session: session, display: display,
            time: ProcessInfo.processInfo.systemUptime, grant: grant, checkpoint: checkpoint), name: notificationName)
    }
    deinit { DistributedNotificationCenter.default().removeObserver(self) }
}
