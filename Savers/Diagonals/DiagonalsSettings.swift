import AppKit

enum DiagonalGeometry: String, Codable, CaseIterable {
    case classic, fineLines, boldBands, mixedWidths, softCurves, rollingHills, woven, pixelSteps, sineRibbons, organicFlow, dynamicGeometry, mosaic
}
enum DiagonalMaterial: String, Codable, CaseIterable {
    case velvetGlow, pastelHills, threadwork, pixelDream, risograph, paperCut, stainedGlass, neon, satin, minimal, candy, midnight
}
enum DiagonalMotion: String, Codable, CaseIterable { case drift, flow, breathing, undulation, parallax, morph, colorJourney, still }
enum DiagonalPattern: String, Codable, CaseIterable {
    case none, hearts, stars, spades, diamonds, circles, dots, triangles, squares, crosses, moons, flowers, sineWaves, zigzags, chevrons, dashes, glyphs
}
enum DiagonalPalette: String, Codable, CaseIterable {
    case aurora, sunsetSorbet, oceanDepths, springGarden, electricDreams, lavenderHaze, warmEarth, candyShop, autumnLeaves, vintageComputer, tropical, monochrome, rainbow, jewelTones, nordicWinter, custom
    var colors: [RGB] {
        let hex: [UInt32]
        switch self {
        case .aurora: hex = [0x163947,0x226b72,0x62baa0,0xd3cb9a,0x9e72a1,0x433f69]
        case .sunsetSorbet: hex = [0x604d80,0xb37195,0xe7a4a1,0xf2c5a5,0xe9dca9,0xb9c7ae]
        case .oceanDepths: hex = [0x102d42,0x174859,0x267985,0x69a8ad,0xb3c9c2,0x47687b]
        case .springGarden: hex = [0x315e59,0x799768,0xbac29a,0xf0dbad,0xe2a49a,0xad707f]
        case .electricDreams: hex = [0x251a48,0x573589,0xae4ca9,0xf38a9b,0x42c3c6,0xd3de7c]
        case .lavenderHaze: hex = [0x4b436c,0x7d709c,0xb8a6ca,0xddcbdb,0xeee1ca,0xa2b6b5]
        case .warmEarth: hex = [0x573e3a,0x9e5e49,0xcb8f65,0xe3bf8b,0x8a9577,0x4b6e68]
        case .candyShop: hex = [0xc05882,0xee99ae,0xf5c790,0xf0dfac,0x86c7bd,0x968cc4]
        case .autumnLeaves: hex = [0x493f45,0x885248,0xbb704d,0xdba45a,0xddd0a0,0x737c5b]
        case .vintageComputer: hex = [0x243b46,0x4a7779,0x98b694,0xe0d2a0,0xd8976c,0xae646a]
        case .tropical: hex = [0x1c5361,0x2c9a94,0x8bc8a4,0xf0d08b,0xed9b75,0xbf6280]
        case .monochrome: hex = [0x242f3b,0x465462,0x78848d,0xacb4b7,0xe0dfd5,0x969ba0]
        case .rainbow: hex = [0xd77b88,0xe8ac78,0xe5d59a,0x83b9a0,0x6b9db6,0xa290bf]
        case .jewelTones: hex = [0x23334a,0x226c72,0x549585,0xc2a15f,0xa45b6d,0x654b80]
        case .nordicWinter: hex = [0x364b61,0x6c8499,0xa8bcc5,0xd9dfd8,0xe9d6bb,0xb1a6b4]
        case .custom: return DiagonalPalette.aurora.colors
        }
        return hex.map { RGB(Double(($0 >> 16)&255)/255,Double(($0 >> 8)&255)/255,Double($0&255)/255) }
    }
}
func diagonalTitle(_ value: String) -> String {
    value.reduce(into: "") { result, char in
        if char.isUppercase { result += " " }; result.append(char)
    }.capitalized
}

struct DiagonalsSettings: Codable, Equatable {
    var geometry = DiagonalGeometry.softCurves
    var material = DiagonalMaterial.satin
    var palette = DiagonalPalette.aurora
    var motion = DiagonalMotion.drift
    var pattern = DiagonalPattern.none
    var angle = 38.0
    var count = 7.0
    var width = 0.985
    var variation = 0.08
    var curvature = 0.4
    var frequency = 1.0
    var softness = 0.12
    var texture = 0.3
    var grain = 0.16
    var glow = 0.18
    var saturation = 1.0
    var brightness = 1.0
    var colorCycle = 0.0
    var patternSize = 0.3
    var patternSpacing = 1.0
    var patternOpacity = 0.35
    var speed = 0.4
    var reverse = false
    var reducedMotion = false
    var seed: UInt64 = 42
    var background = RGB(0.055,0.09,0.13)
    var customColors = DiagonalPalette.aurora.colors
    static let ranges: [(String, WritableKeyPath<Self,Double>, ClosedRange<Double>)] = [
        ("Angle",\.angle, -90...90),("Band count",\.count,4...36),("Band width",\.width,0.25...1),
        ("Width variation",\.variation,0...0.7),("Curvature",\.curvature,0...1),("Wave frequency",\.frequency,0.3...3),
        ("Edge softness",\.softness,0...1),("Texture",\.texture,0...1),("Grain",\.grain,0...0.6),("Glow",\.glow,0...0.7),
        ("Saturation",\.saturation,0...1.5),("Brightness",\.brightness,0.3...1.3),("Color journey",\.colorCycle,0...1),
        ("Motif size",\.patternSize,0.1...0.75),("Motif spacing",\.patternSpacing,0.5...3),("Motif opacity",\.patternOpacity,0...1),
        ("Speed",\.speed,0...1.5)
    ]
    func sanitized() -> Self {
        var result = self
        for (_,key,range) in Self.ranges { result[keyPath:key] = artClamp(self[keyPath:key],range.lowerBound,range.upperBound,Self()[keyPath:key]) }
        if !background.valid {result.background = Self().background}
        result.customColors = Array(customColors.filter(\.valid).prefix(6))
        if result.customColors.count < 2 {result.customColors = Self().customColors}
        return result
    }
    init() {}
    init(from decoder: Decoder) throws {
        self.init();let c=try decoder.container(keyedBy:CodingKeys.self)
        geometry=(try? c.decode(DiagonalGeometry.self,forKey:.geometry)) ?? geometry
        material=(try? c.decode(DiagonalMaterial.self,forKey:.material)) ?? material
        palette=(try? c.decode(DiagonalPalette.self,forKey:.palette)) ?? palette
        motion=(try? c.decode(DiagonalMotion.self,forKey:.motion)) ?? motion
        pattern=(try? c.decode(DiagonalPattern.self,forKey:.pattern)) ?? pattern
        angle=(try? c.decode(Double.self,forKey:.angle)) ?? angle
        count=(try? c.decode(Double.self,forKey:.count)) ?? count
        width=(try? c.decode(Double.self,forKey:.width)) ?? width
        variation=(try? c.decode(Double.self,forKey:.variation)) ?? variation
        curvature=(try? c.decode(Double.self,forKey:.curvature)) ?? curvature
        frequency=(try? c.decode(Double.self,forKey:.frequency)) ?? frequency
        softness=(try? c.decode(Double.self,forKey:.softness)) ?? softness
        texture=(try? c.decode(Double.self,forKey:.texture)) ?? texture
        grain=(try? c.decode(Double.self,forKey:.grain)) ?? grain
        glow=(try? c.decode(Double.self,forKey:.glow)) ?? glow
        saturation=(try? c.decode(Double.self,forKey:.saturation)) ?? saturation
        brightness=(try? c.decode(Double.self,forKey:.brightness)) ?? brightness
        colorCycle=(try? c.decode(Double.self,forKey:.colorCycle)) ?? colorCycle
        patternSize=(try? c.decode(Double.self,forKey:.patternSize)) ?? patternSize
        patternSpacing=(try? c.decode(Double.self,forKey:.patternSpacing)) ?? patternSpacing
        patternOpacity=(try? c.decode(Double.self,forKey:.patternOpacity)) ?? patternOpacity
        speed=(try? c.decode(Double.self,forKey:.speed)) ?? speed
        reverse=(try? c.decode(Bool.self,forKey:.reverse)) ?? reverse
        reducedMotion=(try? c.decode(Bool.self,forKey:.reducedMotion)) ?? reducedMotion
        seed=(try? c.decode(UInt64.self,forKey:.seed)) ?? seed
        background=(try? c.decode(RGB.self,forKey:.background)) ?? background
        customColors=(try? c.decode([RGB].self,forKey:.customColors)) ?? customColors
    }
    var colors: [RGB] {palette == .custom ? sanitized().customColors : palette.colors}
}

struct DiagonalPreset: Codable, Equatable {
    let name: String
    var settings: DiagonalsSettings
    static let builtins: [Self] = {
        let recipes: [(String,DiagonalGeometry,DiagonalMaterial,DiagonalPalette,DiagonalPattern,DiagonalMotion)] = [
            ("Silk Aurora",.softCurves,.satin,.aurora,.none,.drift),
            ("Strawberry Hills",.rollingHills,.pastelHills,.sunsetSorbet,.none,.breathing),
            ("Midnight Threads",.woven,.threadwork,.nordicWinter,.dashes,.flow),
            ("Pixel Sunset",.pixelSteps,.pixelDream,.vintageComputer,.stars,.drift),
            ("Paper Garden",.mixedWidths,.paperCut,.springGarden,.flowers,.drift),
            ("Neon Current",.sineRibbons,.neon,.electricDreams,.none,.flow),
            ("Electric Quilt",.woven,.threadwork,.jewelTones,.diamonds,.still),
            ("Quiet Ocean",.boldBands,.midnight,.oceanDepths,.none,.undulation),
            ("Lavender Drift",.fineLines,.minimal,.lavenderHaze,.none,.drift),
            ("Velvet Constellation",.organicFlow,.velvetGlow,.electricDreams,.dots,.morph),
            ("Golden Hour",.classic,.risograph,.warmEarth,.circles,.drift),
            ("Soft Geometry",.mosaic,.paperCut,.candyShop,.none,.parallax),
            ("Jewel Window",.classic,.stainedGlass,.jewelTones,.diamonds,.colorJourney),
            ("Candy Ribbon",.dynamicGeometry,.candy,.candyShop,.hearts,.breathing)
        ]
        return recipes.enumerated().map { index,recipe in
            var s = DiagonalsSettings();s.geometry=recipe.1;s.material=recipe.2;s.palette=recipe.3;s.pattern=recipe.4;s.motion=recipe.5
            s.seed=UInt64(index+42);s.texture = recipe.2 == .threadwork ? 0.65:0.3
            if recipe.1 == .fineLines {s.count=24;s.width=0.4}
            if recipe.1 == .boldBands || recipe.1 == .rollingHills {s.count=5}
            if recipe.1 == .rollingHills {s.width=1;s.variation=0;s.curvature=0.8;s.background=RGB(0.90,0.76,0.71)}
            if recipe.1 == .woven {s.width=0.95;s.variation=0;s.curvature=0;s.count=8}
            if recipe.2 == .pixelDream {s.patternOpacity=0.8;s.patternSize=0.62;s.grain=0;s.count=8}
            if recipe.2 == .neon || recipe.2 == .velvetGlow {s.width=0.72;s.glow=0.45}
            if recipe.2 == .risograph || recipe.2 == .paperCut {s.background=RGB(0.92,0.89,0.81)}
            if recipe.2 == .velvetGlow {s.palette = .oceanDepths;s.count=5;s.width=0.9;s.glow=0.25;s.patternOpacity=0.22}
            if recipe.2 == .neon {s.count=10;s.width=0.6}
            return Self(name:recipe.0,settings:s)
        }
    }()
}

/// Portable appearance only. Strict envelope; no URLs, executable content or paths.
struct DiagonalPresetFile: Codable {
    var version = 1
    let preset: DiagonalPreset
    static let maximumBytes = 32_768
    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes else {throw CocoaError(.fileReadTooLarge)}
        guard let object=try JSONSerialization.jsonObject(with:data) as? [String:Any],Set(object.keys)==["version","preset"],
              let preset=object["preset"] as? [String:Any],Set(preset.keys)==["name","settings"],
              let settings=preset["settings"] as? [String:Any],
              let known=try JSONSerialization.jsonObject(with:JSONEncoder().encode(DiagonalsSettings())) as? [String:Any],
              Set(settings.keys)==Set(known.keys) else {throw CocoaError(.fileReadCorruptFile)}
        let value = try JSONDecoder().decode(Self.self,from:data)
        // Preference recovery is deliberately tolerant; portable imports are not.
        let canonical=try JSONSerialization.jsonObject(with:JSONEncoder().encode(value.preset.settings)) as? NSDictionary
        guard canonical == settings as NSDictionary else {throw CocoaError(.fileReadCorruptFile)}
        guard value.version == 1, !value.preset.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              value.preset.name.count <= 80, value.preset.settings == value.preset.settings.sanitized() else {throw CocoaError(.fileReadCorruptFile)}
        return value
    }
}
