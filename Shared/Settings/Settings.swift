import AppKit
import ScreenSaver

enum SaverKind: String, CaseIterable, Codable {
    case worldClockRoom, cityDrift, voxelCosmos, paperSky, dapple, flourish, lattice, strawberryFieldsForever, goodResearchTakesTime, yearsInBloom, commonplace, diagonals, collectionShuffle
    var title: String {
        switch self { case .collectionShuffle: return "Collection Shuffle"; case .diagonals: return "Diagonals"; case .yearsInBloom: return "Years in Bloom"; case .commonplace: return "Commonplace"; case .worldClockRoom: return "World Clock Room"; case .cityDrift: return "City Drift"; case .voxelCosmos: return "Voxel Cosmos"; case .paperSky: return "Paper Sky"; case .dapple: return "Dapple"; case .flourish: return "Flourish"; case .lattice: return "Lattice"; case .strawberryFieldsForever: return "Strawberry Fields Forever"; case .goodResearchTakesTime: return "Good Research Takes Time" }
    }
    var identifier: String { "com.someoneintexas.screensavers.\(rawValue.lowercased())" }
}

struct RGB: Codable, Equatable {
    var r: Double; var g: Double; var b: Double
    var color: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? .gray
        self.init(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }
    var valid: Bool { [r,g,b].allSatisfy { $0.isFinite && (0...1).contains($0) } }
}

enum MapPalette: String, CaseIterable, Codable { case original, ink, blueprint, night, paper, terminal }
enum MapStyle: String, CaseIterable, Codable { case online, lines, traditional }

struct SaverSettings: Codable, Equatable {
    var shuffle = ShuffleSettings()
    var diagonals = DiagonalsSettings()
    var bloom = BloomSettings()
    var commonplace = CommonplaceSettings()
    var strawberry = StrawberrySettings()
    var research = ResearchSettings()
    var flourish = FlourishSettings()
    var lattice = LatticeSettings()
    var dapple = DappleSettings()
    var cosmos = CosmosSettings()
    var paperSky = PaperSkySettings()
    var floor = RGB(0.16, 0.20, 0.22)
    var face = RGB(0.89, 0.86, 0.76)
    static let maximumSpeed = 16.0
    var speed = 6.0
    var density = 1.0
    var smoothSeconds = true
    var labels = true
    var palette = MapPalette.paper
    var intensity = 0.85
    var grain = false
    var vignette = false
    let mapSourceVersion = 1
    var mapStyle = MapStyle.online
    var streetLabels = false
    var water = true
    var parks = false
    var pointsOfInterest = false
    init() {}
    private enum CodingKeys: String, CodingKey {
        case shuffle, diagonals, cosmos, paperSky, dapple, flourish, lattice, strawberry, research, bloom, commonplace
        case floor, face, speed, density, smoothSeconds, labels, palette, intensity, grain, vignette
        case mapSourceVersion, mapStyle, streetLabels, water, parks, pointsOfInterest
    }
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shuffle = (try? c.decodeIfPresent(ShuffleSettings.self, forKey: .shuffle)) ?? shuffle
        diagonals = (try? c.decodeIfPresent(DiagonalsSettings.self, forKey: .diagonals)) ?? diagonals
        bloom = (try? c.decodeIfPresent(BloomSettings.self, forKey: .bloom)) ?? bloom
        commonplace = (try? c.decodeIfPresent(CommonplaceSettings.self, forKey: .commonplace)) ?? commonplace
        strawberry = (try? c.decodeIfPresent(StrawberrySettings.self, forKey: .strawberry)) ?? strawberry
        research = (try? c.decodeIfPresent(ResearchSettings.self, forKey: .research)) ?? research
        flourish = (try? c.decodeIfPresent(FlourishSettings.self, forKey: .flourish)) ?? flourish
        lattice = (try? c.decodeIfPresent(LatticeSettings.self, forKey: .lattice)) ?? lattice
        dapple = (try? c.decodeIfPresent(DappleSettings.self, forKey: .dapple)) ?? dapple
        paperSky = (try? c.decodeIfPresent(PaperSkySettings.self, forKey: .paperSky)) ?? paperSky
        cosmos = (try? c.decodeIfPresent(CosmosSettings.self, forKey: .cosmos)) ?? cosmos
        // Colors recover per channel using the owning color's default.
        enum Channel: String, CodingKey { case r, g, b }
        func color(_ key: CodingKeys, fallback: RGB) -> RGB {
            guard let channels = try? c.nestedContainer(keyedBy: Channel.self, forKey: key) else { return fallback }
            func component(_ channel: Channel, _ value: Double) -> Double {
                guard let decoded = try? channels.decode(Double.self, forKey: channel),
                      decoded.isFinite, (0...1).contains(decoded) else { return value }
                return decoded
            }
            return RGB(component(.r, fallback.r), component(.g, fallback.g), component(.b, fallback.b))
        }
        floor = color(.floor, fallback: floor)
        face = color(.face, fallback: face)
        speed = (try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? speed
        density = (try? c.decodeIfPresent(Double.self, forKey: .density)) ?? density
        smoothSeconds = (try? c.decodeIfPresent(Bool.self, forKey: .smoothSeconds)) ?? smoothSeconds
        labels = (try? c.decodeIfPresent(Bool.self, forKey: .labels)) ?? labels
        palette = (try? c.decodeIfPresent(MapPalette.self, forKey: .palette)) ?? palette
        intensity = (try? c.decodeIfPresent(Double.self, forKey: .intensity)) ?? intensity
        grain = (try? c.decodeIfPresent(Bool.self, forKey: .grain)) ?? grain
        vignette = (try? c.decodeIfPresent(Bool.self, forKey: .vignette)) ?? vignette
        mapStyle = (try? c.decodeIfPresent(MapStyle.self, forKey: .mapStyle)) ?? mapStyle
        if (!c.contains(.mapSourceVersion) || (try? c.decodeNil(forKey: .mapSourceVersion)) == true), mapStyle == .lines { mapStyle = .online }
        streetLabels = (try? c.decodeIfPresent(Bool.self, forKey: .streetLabels)) ?? streetLabels
        water = (try? c.decodeIfPresent(Bool.self, forKey: .water)) ?? water
        parks = (try? c.decodeIfPresent(Bool.self, forKey: .parks)) ?? parks
        pointsOfInterest = (try? c.decodeIfPresent(Bool.self, forKey: .pointsOfInterest)) ?? pointsOfInterest
    }
    func sanitized() -> Self {
        var copy = self
        copy.shuffle = shuffle.sanitized()
        copy.diagonals = diagonals.sanitized()
        if let art = bloom.illustration { copy.bloom.illustration = art.sanitized() }
        copy.commonplace = commonplace.sanitized()
        copy.strawberry = strawberry.sanitized()
        copy.research = research.sanitized()
        copy.flourish = flourish.sanitized()
        copy.lattice = lattice.sanitized()
        copy.dapple = dapple.sanitized()
        copy.cosmos = cosmos.sanitized()
        copy.paperSky = paperSky.sanitized()
        if !copy.floor.valid { copy.floor = Self().floor }
        if !copy.face.valid { copy.face = Self().face }
        copy.speed = speed.isFinite ? min(Self.maximumSpeed, max(0, speed)) : Self().speed
        copy.density = density.isFinite ? min(1.4, max(0.7, density)) : 1
        copy.intensity = intensity.isFinite ? min(1, max(0, intensity)) : 0.85
        return copy
    }
}

final class SettingsStore {
    let defaults: UserDefaults
    let kind: SaverKind
    init(_ kind: SaverKind, defaults: UserDefaults? = nil) {
        self.kind = kind
        self.defaults = defaults ?? ScreenSaverDefaults(forModuleWithName: kind.identifier) ?? UserDefaults(suiteName: kind.identifier)!
    }
    var value: SaverSettings {
        get {
            if let data = defaults.data(forKey: "settings.v2"),
               let value = try? JSONDecoder().decode(SaverSettings.self, from: data) { return value.sanitized() }
            guard let data = defaults.data(forKey: "settings.v1"),
                  var value = try? JSONDecoder().decode(SaverSettings.self, from: data) else { return .init() }
            // Preserve a paused camera and the relative preference while upgrading the old range.
            value.speed = value.speed.isFinite ? min(2, max(0, value.speed)) * 6 : SaverSettings().speed
            let migrated = value.sanitized()
            if let encoded = try? JSONEncoder().encode(migrated) { defaults.set(encoded, forKey: "settings.v2") }
            return migrated
        }
        set {
            if let data = try? JSONEncoder().encode(newValue.sanitized()) {
                defaults.set(data, forKey: "settings.v2")
                defaults.synchronize()
            }
        }
    }
    func reset() {
        defaults.removeObject(forKey: "settings.v1"); defaults.removeObject(forKey: "settings.v2")
        defaults.synchronize()
    }
}
