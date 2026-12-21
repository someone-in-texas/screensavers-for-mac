import AppKit

/// Only these scenes can supply artwork. No identifiers, settings or default
/// choices are added to the remaining savers.
extension SaverKind {
    var wallpaperStateType: WallpaperState.Type? {
        switch self {
        case .diagonals: return DiagonalWallpaperState.self
        case .dapple: return DappleWallpaperState.self
        case .flourish: return FlourishWallpaperState.self
        case .paperSky: return PaperSkyWallpaperState.self
        default: return nil
        }
    }
}

protocol WallpaperSource: AnyObject {
    func wallpaperCheckpoint() -> WallpaperCheckpoint?
}

protocol WallpaperState: Codable {
    static var kind: SaverKind { get }
    var isValid: Bool { get }
    func makeRenderer() -> WallpaperRenderer
}

extension WallpaperState {
    func checkpoint() -> WallpaperCheckpoint? {
        guard isValid, let data = try? JSONEncoder().encode(self),
              data.count <= WallpaperCheckpoint.maximumBytes else { return nil }
        return WallpaperCheckpoint(kind: Self.kind.rawValue, state: data)
    }

    static func read(_ data: Data) -> WallpaperState? {
        // Preferences recover malformed fields using defaults. A handoff must
        // instead describe one exact composition, including all typed fields.
        guard let value = try? JSONDecoder().decode(Self.self, from: data), value.isValid,
              let encoded = try? JSONEncoder().encode(value),
              let original = try? JSONSerialization.jsonObject(with: data),
              let canonical = try? JSONSerialization.jsonObject(with: encoded),
              let lhs = try? JSONSerialization.data(withJSONObject: original, options: .sortedKeys),
              let rhs = try? JSONSerialization.data(withJSONObject: canonical, options: .sortedKeys),
              lhs == rhs else { return nil }
        return value
    }
}

struct WallpaperCheckpoint: Codable, Equatable {
    static let maximumBytes = 12_000
    var version = 1
    let kind: String
    let state: Data
    var artwork: WallpaperState? {
        guard version == 1, state.count <= Self.maximumBytes,
              let type = SaverKind(rawValue: kind)?.wallpaperStateType else { return nil }
        return type.read(state)
    }
    var isValid: Bool { artwork != nil }
}

struct DiagonalWallpaperState: WallpaperState {
    static let kind = SaverKind.diagonals
    let settings: DiagonalsSettings
    let elapsed: Double
    var isValid: Bool { (0...1_000_000_000).contains(elapsed) && settings == settings.sanitized() }
    var speed: Double { settings.motion == .still ? 0 : settings.speed * (settings.reducedMotion ? 0.15 : 1) }
    func makeRenderer() -> WallpaperRenderer { DiagonalWallpaperRenderer(self) }
}

/// Static radii, phases, colors and lanes come from the exact launch seed and
/// initial event setting. Only the evolving coordinates travel over the wire.
struct DappleWallpaperState: WallpaperState {
    static let kind = SaverKind.dapple
    let settings: DappleSettings
    let seed: UInt64
    let initialEvents: Bool
    let aspect: Double
    let elapsed: Double
    let remainder: Double
    let dots: [[Double]]

    var isValid: Bool {
        guard settings == settings.sanitized(), (0.03...32).contains(aspect),
              (0...1_000_000_000).contains(elapsed), (-1e-8...(1.0 / 120)).contains(remainder),
              dots.count == DappleSimulation.dotCount(aspect: aspect, settings: settings) else { return false }
        return dots.allSatisfy { row in
            guard row.count == 9, row.allSatisfy(\.isFinite) else { return false }
            return (-400...(max(320, aspect * 900) + 400)).contains(row[0]) && (-500...1500).contains(row[1])
                && abs(row[2]) < 300 && abs(row[3]) < 300 && (0...12).contains(row[4])
                && abs(row[5]) < 100 && (0...0.1).contains(row[6]) && abs(row[7]) < 1e10
                && (0...(elapsed + 60)).contains(row[8])
        }
    }
    func makeRenderer() -> WallpaperRenderer {
        LayerWallpaperRenderer(scene: DappleScene(wallpaper: self), allowsMotion: settings.speed > 0)
    }
}

struct FlourishWallpaperState: WallpaperState {
    static let kind = SaverKind.flourish
    let settings: FlourishSettings
    let seed: UInt64
    let paperSeed: UInt64
    let fadingSeed: UInt64?
    let age: Double
    var isValid: Bool {
        settings == settings.sanitized() && (0...281).contains(age) && (fadingSeed == nil || age < 14)
    }
    func makeRenderer() -> WallpaperRenderer {
        LayerWallpaperRenderer(scene: FlourishScene(wallpaper: self), allowsMotion: age < 248 || settings.breeze)
    }
}

struct PaperSkyWallpaperState: WallpaperState {
    static let kind = SaverKind.paperSky
    let settings: PaperSkySettings
    let seed: UInt64
    let elapsed: Double
    let from: PaperSkyScene.Camera
    let to: PaperSkyScene.Camera
    let blendTime: Double
    var isValid: Bool {
        settings == settings.sanitized() && (0...1_000_000_000).contains(elapsed)
            && (0...7).contains(blendTime) && [from, to].allSatisfy {
                (0...1.5).contains($0.yaw) && (0...0.5).contains($0.pitch) && (0...1).contains($0.perspective)
            }
    }
    func makeRenderer() -> WallpaperRenderer {
        LayerWallpaperRenderer(scene: PaperSkyScene(wallpaper: self),
                               allowsMotion: settings.speed > 0 || (blendTime < 7 && from != to))
    }
}
