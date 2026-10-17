import AppKit

func runSettingsRecoveryTests() {
// Settings: defaults, persistent round-trip, corruption, range validation, distinct modules.
let suiteA = "screensavers.tests.a.\(UUID().uuidString)"
let suiteB = "screensavers.tests.b.\(UUID().uuidString)"
let defaultsA = UserDefaults(suiteName: suiteA)!, defaultsB = UserDefaults(suiteName: suiteB)!
defer { defaultsA.removePersistentDomain(forName: suiteA); defaultsB.removePersistentDomain(forName: suiteB) }
let a = SettingsStore(.worldClockRoom, defaults: defaultsA), b = SettingsStore(.cityDrift, defaults: defaultsB)
expect(a.value == SaverSettings(), "default settings")
var value = a.value; value.speed = 1.7; value.palette = .blueprint; value.floor = RGB(0.1, 0.2, 0.3)
a.value = value
expect(SettingsStore(.worldClockRoom, defaults: UserDefaults(suiteName: suiteA)!).value == value, "persistent round-trip")
expect(b.value == SaverSettings(), "settings are isolated")
expect(SaverKind.worldClockRoom.identifier != SaverKind.cityDrift.identifier, "unique production domains")
value.speed = .infinity; value.density = -500; value.floor = RGB(-1, 8, 3)
expect(value.sanitized().speed == 6 && value.sanitized().density == 0.7 && value.sanitized().floor == SaverSettings().floor, "sanitize invalid settings")
defaultsA.set(Data("invalid".utf8), forKey: "settings.v2"); expect(a.value == SaverSettings(), "corrupt settings fallback")
a.value = value.sanitized(); a.reset(); expect(a.value == SaverSettings(), "reset defaults")

// Upgrade existing appearance preferences once, including an explicitly paused camera.
var legacy = SaverSettings(); legacy.speed = 1.5; legacy.palette = .terminal
try! defaultsA.set(JSONEncoder().encode(legacy), forKey: "settings.v1")
expect(a.value.speed == 9 && a.value.palette == .terminal, "legacy motion upgrade preserves appearance")
expect(a.value.speed == 9, "migration is not applied twice")
a.reset(); legacy.speed = 0
try! defaultsA.set(JSONEncoder().encode(legacy), forKey: "settings.v1")
expect(a.value.speed == 0, "migration preserves pause")
a.reset()
expect(SaverSettings().speed == 6 && SaverSettings.maximumSpeed == 16, "new motion defaults and range")

// Adding map detail settings must not erase an older installation's preferences.
let olderJSON = Data(#"{"speed":8.5,"palette":"blueprint","vignette":true,"labels":false}"#.utf8)
defaultsA.set(olderJSON, forKey: "settings.v2")
expect(a.value.speed == 8.5 && a.value.palette == .blueprint && a.value.vignette && !a.value.labels, "old appearance settings survive added detail fields")
expect(a.value.mapStyle == .online && !a.value.streetLabels && a.value.water && !a.value.pointsOfInterest && !a.value.parks, "missing water preference gets the new default without losing appearance")
var savedWater = a.value; savedWater.water = false; a.value = savedWater
expect(!a.value.water, "explicit disabled water preference survives upgrade")
var details = a.value; details.streetLabels = true; details.water = true; details.pointsOfInterest = true; details.parks = true; details.mapStyle = .traditional
a.value = details
expect(a.value == details, "all map detail preferences persist")
a.reset()
expect(!a.value.vignette && a.value.mapStyle == .online, "reset returns to default map appearance")

}

func runFieldRecoveryTests() {
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    do {
        var custom = SaverSettings()
        custom.speed = 0; custom.labels = false; custom.water = false
        custom.floor = RGB(0.2, 0.4, 0.6); custom.face = RGB(0.7, 0.8, 0.9)
        custom.bloom.fixedSeedEnabled = false; custom.bloom.seed = UInt64.max
        custom.cosmos.composition = .upperLeft; custom.cosmos.speed = 0; custom.paperSky.sun = false
        custom.commonplace.interests = ["Geology"]
        let data = try encoder.encode(custom)
        guard let base = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        // Every encoded root and scene field, including optional nested art records.
        var complete = base
        complete["bloom"] = try JSONSerialization.jsonObject(with: encoder.encode({ () -> BloomSettings in
            var b = custom.bloom; b.illustration = BloomArtSettings(); return b
        }()))
        for (group, raw) in complete {
            let fields = raw as? [String: Any]
            let paths = fields.map { $0.keys.map { [group, $0] } } ?? [[group]]
            for path in paths {
                for bad: Any in [NSNull(), ["wrong": "type"], "unknown-future-case"] {
                    var fixture = complete
                    if path.count == 2 {
                        var nested = fields!; nested[path[1]] = bad; fixture[group] = nested
                    } else { fixture[group] = bad }
                    let bytes = try JSONSerialization.data(withJSONObject: fixture)
                    let recovered = try decoder.decode(SaverSettings.self, from: bytes).sanitized()
                    let roundtrip = try decoder.decode(SaverSettings.self, from: encoder.encode(recovered))
                    expect(roundtrip == recovered, "recovered roundtrip: \(path.joined(separator: "."))")
                    // Every untouched root field must survive, even if its neighbor is damaged.
                    let encoded = try JSONSerialization.jsonObject(with: encoder.encode(recovered)) as! NSDictionary
                    let expected = try JSONSerialization.jsonObject(with: encoder.encode(try decoder.decode(SaverSettings.self, from: JSONSerialization.data(withJSONObject: complete)))) as! NSDictionary
                    for key in complete.keys where key != group {
                        expect(NSDictionary(dictionary: [key: encoded[key] as Any]).isEqual(to: [key: expected[key] as Any]), "damage in \(path) preserves \(key)")
                    }
                    if path.count == 2, let recoveredGroup = encoded[group] as? NSDictionary {
                        for key in fields!.keys where key != path[1] {
                            expect(NSDictionary(dictionary: [key: recoveredGroup[key] as Any]).isEqual(to: [key: fields![key] as Any]), "damage in \(path) preserves sibling \(key)")
                        }
                    }
                }
            }
        }
        // Explicit nested optional records: preserve every valid sibling.
        let nestedFixtures: [(String, (SaverSettings) -> Bool)] = [
            (#"{"research":{"fineArt":{"drawing":"Blueprint","palette":"future","chair":"Still"}}}"#, { $0.research.fineArt.drawing == .blueprint && $0.research.fineArt.chair == .still && $0.research.fineArt.palette == .ivory }),
            (#"{"strawberry":{"fineArt":{"composition":"Triptych","texture":false,"signal":"Hidden"}}}"#, { $0.strawberry.fineArt.composition == .triptych && $0.strawberry.fineArt.signal == .hidden && $0.strawberry.fineArt.texture == .paper }),
            (#"{"bloom":{"fixedSeedEnabled":false,"illustration":{"rendering":"organic","wetEdges":"broken","paperGrain":0.8}}}"#, { $0.bloom.fixedSeedEnabled == false && $0.bloom.art.rendering == .organic && $0.bloom.art.paperGrain == 0.8 && $0.bloom.art.wetEdges == 0.25 }),
            (#"{"cosmos":{"storedComposition":"future","speed":0,"labels":false}}"#, { $0.cosmos.composition == .varied && $0.cosmos.speed == 0 && !$0.cosmos.labels })
        ]
        for (json, check) in nestedFixtures {
            let value = try decoder.decode(SaverSettings.self, from: Data(json.utf8))
            expect(check(value), "nested field recovery: \(json)")
            let restored = try decoder.decode(SaverSettings.self, from: encoder.encode(value))
            expect(restored == value, "nested recovery saved roundtrip")
        }
        for json in [#"{"palette":"future","speed":0,"labels":false,"face":{"r":0.7,"g":0.8,"b":0.9}}"#,
                     #"{"palette":[],"speed":0,"labels":false,"face":{"r":0.7,"g":0.8,"b":0.9},"bloom":{"seed":18446744073709551616}}"#] {
            let suite = "screensavers.recovery.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let bytes = Data(json.utf8); defaults.set(bytes, forKey: "settings.v2")
            let store = SettingsStore(.cityDrift, defaults: defaults)
            let value = store.value
            expect(value.speed == 0 && !value.labels && value.face == custom.face, "corrupt palette preserves valid clock color, false and pause")
            let panel = ConfigurationController(store: store) { _ in }
            panel.prepareForPresentation()
            expect(defaults.data(forKey: "settings.v2") == bytes, "opening recovery does not rewrite stored record")
            var session = OptionsSession(value); session.reset(); store.reset(); session.revert(); store.value = session.current
            expect(store.value == value, "reset/revert persists recovered opening preferences")
            panel.dismiss(returnCode: .cancel)
        }
        for marker in ["", ",\"mapSourceVersion\":null", ",\"mapSourceVersion\":\"broken\"", ",\"mapSourceVersion\":1"] {
            let value = try decoder.decode(SaverSettings.self, from: Data(("{\"mapStyle\":\"lines\"" + marker + "}").utf8))
            expect(value.mapStyle == (marker.isEmpty || marker.contains("null") ? .online : .lines), "map migration distinguishes missing/null from malformed version")
        }
        var runtime = custom; runtime.bloom.illustration = BloomArtSettings(); runtime.bloom.illustration?.wetEdges = .infinity
        runtime.cosmos.speed = .nan; runtime.paperSky.glow = .infinity
        expect((try? encoder.encode(runtime.sanitized())) != nil, "runtime non-finite fields sanitize before persistence")
        for text in ["", "-1", "+1", "1.0", "18446744073709551616", "１２"] { expect(ConfigurationSeed.parse(text) == nil, "shared seed rejects \(text)") }
        expect(ConfigurationSeed.parse(" 18446744073709551615 ") == UInt64.max && ConfigurationSeed.parse("0") == 0, "shared seed accepts full UInt64 range")
    } catch { expect(false, "field recovery fixtures: \(error)") }
}
