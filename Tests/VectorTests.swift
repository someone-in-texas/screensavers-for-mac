import AppKit
import Foundation

// Synthetic MVT protobufs, generated locally. Tests never request public tiles.
private func vint(_ n: UInt64) -> Data {
    var n = n, data = Data()
    repeat { let b = UInt8(n & 127); n >>= 7; data.append(b | (n == 0 ? 0 : 128)) } while n > 0
    return data
}
private func field(_ id: Int, _ n: Int) -> Data { vint(UInt64(id << 3)) + vint(UInt64(n)) }
private func message(_ id: Int, _ data: Data) -> Data { vint(UInt64(id << 3 | 2)) + vint(UInt64(data.count)) + data }
private func packed(_ ints: [Int]) -> Data { ints.reduce(Data()) { $0 + vint(UInt64($1)) } }
private func feature(_ type: Int, _ geometry: [Int], _ tags: [Int] = [0, 0, 1, 1]) -> Data {
    message(2, packed(tags)) + field(3, type) + message(4, packed(geometry))
}
private func layer(_ name: String, type: Int, kind: String, geometry: [Int], version: Int = 2) -> Data {
    message(1, Data(name.utf8)) + message(2, feature(type, geometry)) +
        message(3, Data("kind".utf8)) + message(3, Data("name".utf8)) +
        message(4, message(1, Data(kind.utf8))) + message(4, message(1, Data("Test Street".utf8))) + field(5, 4096) + field(15, version)
}
func syntheticVectorTile() -> Data {
    let road = [9, 0, 4096, 10, 8192, 0] // west-east line at half-tile
    let ring = [9, 512, 512, 26, 3072, 0, 0, 3072, 3071, 0, 15]
    return message(3, layer("streets", type: 2, kind: "residential", geometry: road)) +
        message(3, layer("street_labels", type: 2, kind: "residential", geometry: road)) +
        message(3, layer("water_polygons", type: 3, kind: "water", geometry: ring)) +
        message(3, layer("land", type: 3, kind: "park", geometry: ring)) +
        message(3, layer("pois", type: 1, kind: "museum", geometry: [9, 2048, 2048]))
}
func runVectorTests() {
    let bytes = syntheticVectorTile()
    let parsed = VectorTile.decode(bytes)
    expect(parsed?.features.count == 5, "MVT extracts all five configurable feature categories")
    expect(parsed?.features[0].paths.first == [CGPoint(x: 0, y: 128), CGPoint(x: 256, y: 128)], "MVT extent and delta geometry decode to tile pixels")
    expect(parsed?.features[2].paths.first?.first == parsed?.features[2].paths.first?.last, "MVT polygon closes its ring")
    expect(VectorTile.decode(Data()) == nil && VectorTile.decode(Data("<html>error</html>".utf8)) == nil, "empty/error responses are not vector tiles")
    expect(VectorTile.decode(Data(repeating: 255, count: 12)) == nil, "MVT overflowing varint is rejected")
    expect(VectorTile.decode(Data(repeating: 0, count: VectorTile.maximumBytes + 1)) == nil, "MVT byte limit")
    for geometry in [[0], [9], [10, 2, 2], [15], [9, 0, 0, 0x7ffffffa]] {
        expect(VectorTile.decode(message(3, layer("streets", type: 2, kind: "primary", geometry: geometry))) == nil, "MVT rejects invalid geometry commands")
    }
    expect(VectorTile.decode(message(3, layer("streets", type: 2, kind: "primary", geometry: [9, 0, 0, 10, 10, 10], version: 99))) == nil, "unsupported MVT version fails quietly")
    let truncated = message(3, layer("streets", type: 2, kind: "primary", geometry: [9, 0, 0, 10, 10, 10]))
    for n in 1..<truncated.count { expect(VectorTile.decode(truncated.prefix(n)) == nil, "truncated protobuf is rejected at byte \(n)") }
    let negative = VectorTile.decode(message(3, layer("streets", type: 2, kind: "primary", geometry: [9, 31, 31, 10, 64, 64])))
    expect(negative?.features.first?.paths.first?.first == CGPoint(x: -1, y: -1), "MVT signed coordinates retain buffered tile edges")
    let city = MapCity.all.first { $0.name == "London" }!
    let center = Mercator.point(latitude: city.latitude, longitude: city.longitude, zoom: city.zoom)
    let id = TileID(z: city.zoom, x: Int(center.x / 256), y: Int(center.y / 256))!
    let placement = TilePlacement(id: id, x: id.x, y: id.y)
    let map = VectorMapSource.compose(city: city, placements: [placement], tiles: [id: parsed!])
    expect(map.roads.count == 1 && map.roads[0].kind == "minor", "online residential roads are retained")
    expect(map.streetNames?.first?.name == "Test Street" && map.pointsOfInterest?.count == 1, "online names and POIs survive composition")
    for mask in 0..<16 {
        var options = SaverSettings(); options.streetLabels = mask & 1 != 0; options.water = mask & 2 != 0
        options.parks = mask & 4 != 0; options.pointsOfInterest = mask & 8 != 0
        let layers = map.detailLayers(settings: options, ink: .white) + map.labelLayers(settings: options, ink: .white, scale: 2)
        let names = Set(layers.compactMap(\.name))
        expect(names.contains("water") == options.water && names.contains("park") == options.parks, "online water/park controls independent (\(mask))")
        expect(names.contains("street-label") == options.streetLabels && names.contains("poi") == options.pointsOfInterest, "online street/POI controls independent (\(mask))")
    }
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let cache = VectorMapSource.makeCache(directory: temp)
    let transport = MockTransport()
    let source = VectorMapSource(networkEnabled: true, cache: cache, transport: transport)
    source.begin(city: city); source.update([placement]); waitUntil { transport.calls.count == 1 }
    expect(transport.calls.first?.request.url?.path.hasSuffix(".mvt") == true, "online source requests MVT, not raster imagery")
    expect(transport.calls.first?.request.value(forHTTPHeaderField: "User-Agent")?.contains("ScreensaversForMac") == true, "vector requests identify app")
    transport.calls[0].completion(bytes, response(200, ["Content-Type": "application/vnd.mapbox-vector-tile", "Cache-Control": "max-age=3600", "ETag": "v1"]), nil)
    waitUntil { source.update([placement]); return source.complete }
    expect(source.map?.roads.isEmpty == false && cache.read(id)?.data == bytes, "downloaded vectors render and persist with HTTP cache metadata")
    source.stop()
    let cachedTransport = MockTransport()
    let cached = VectorMapSource(networkEnabled: true, cache: cache, transport: cachedTransport)
    cached.begin(city: city); cached.update([placement]); waitUntil { cached.update([placement]); return cached.complete }
    expect(cached.complete && cachedTransport.calls.isEmpty, "fresh vector cache reopens without a network request")
    var details = SaverSettings(); details.streetLabels = true; details.water = true; details.parks = true; details.pointsOfInterest = true
    let previousRevision = cached.revision
    cached.configure(settings: details, ink: .blue, scale: 3); cached.update([placement])
    waitUntil { cached.update([placement]); return cached.revision > previousRevision }
    let preparedNames = Set(cached.layers.compactMap(\.name))
    expect(["road", "water", "park", "street-label", "poi"].allSatisfy { preparedNames.contains($0) }, "background preparation publishes all selected detail layers together")
    expect(cached.layers.filter { $0 is CATextLayer }.allSatisfy { $0.contentsScale == 3 }, "prepared text uses the target backing scale")
    let styledRevision = cached.revision
    details.speed = 12; cached.configure(settings: details, ink: .blue, scale: 3); cached.update([placement])
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    expect(cached.revision == styledRevision, "speed-only changes preserve prepared vector geometry")
    cached.stop()
    var stale = cache.read(id)!; stale.expires = .distantPast; stale.mustRevalidate = true; cache.write(stale, id: id)
    let refreshing = VectorMapSource(networkEnabled: true, cache: cache, transport: cachedTransport)
    refreshing.begin(city: city); refreshing.update([placement]); waitUntil { cachedTransport.calls.count == 1 }
    expect(!refreshing.complete && cachedTransport.calls[0].request.value(forHTTPHeaderField: "If-None-Match") == "v1", "expired vector cache honors revalidation")
    cachedTransport.calls[0].completion(nil, response(304, ["Cache-Control": "max-age=3600"]), nil)
    waitUntil { refreshing.update([placement]); return refreshing.complete }
    expect(refreshing.complete, "vector 304 reuses stored geometry")
    refreshing.stop()
    let lateTransport = MockTransport(), missing = TileID(z: 14, x: id.x + 1, y: id.y)!
    let late = VectorMapSource(networkEnabled: true, cache: cache, transport: lateTransport)
    let missingPlacement = TilePlacement(id: missing, x: missing.x, y: missing.y)
    late.begin(city: city); late.update([missingPlacement]); waitUntil { lateTransport.calls.count == 1 }
    late.stop(); waitUntil { lateTransport.calls[0].token.cancelled }
    lateTransport.calls[0].completion(bytes, response(200, ["Content-Type": "application/vnd.mapbox-vector-tile"]), nil)
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(late.map == nil && !late.complete, "stopped vector source cancels and rejects late replies")
    let viewport = CGSize(width: 256, height: 200)
    let ids = CityVisitCache.initialTiles(city: city, viewport: viewport)
    let freshEntry = CachePolicy.entry(data: bytes, response: response(200, ["Cache-Control": "max-age=3600"]), now: Date())!
    for tile in ids { cache.write(freshEntry, id: tile) }
    var selected: CachedVectorVisit?, selectionDone = false
    let cacheReader = VectorMapSource(networkEnabled: false, cache: cache)
    cacheReader.prepare(candidates: [MapCity.all[0], city], viewport: viewport) { selected = $0; selectionDone = true }
    waitUntil { selectionDone }
    expect(selected?.city == city && selected?.tiles.count == ids.count, "vector startup can select any complete cached city")
    var invalidated = freshEntry; invalidated.expires = .distantPast; invalidated.mustRevalidate = true
    cache.write(invalidated, id: ids[0]); selectionDone = false
    cacheReader.prepare(candidates: [city], viewport: viewport) { selected = $0; selectionDone = true }
    waitUntil { selectionDone }
    expect(selectionDone && selected == nil, "vector preload rejects required stale revalidation")
    try! Data("corrupt".utf8).write(to: cache.directory.appendingPathComponent(ids[0].key + ".json"))
    selectionDone = false
    cacheReader.prepare(candidates: [city], viewport: viewport) { selected = $0; selectionDone = true }
    waitUntil { selectionDone }
    expect(selectionDone && selected == nil, "vector preload rejects corrupt records")
    var cancelledDelivered = false
    let cancelled = cacheReader.prepare(candidates: [city], viewport: viewport) { _ in cancelledDelivered = true }
    cancelled.cancel()
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(!cancelledDelivered, "cancelled vector cache scans cannot select a city")
    // The actual scene must select the full catalog online while keeping fallback
    // geometry visible. No live transport is used here.
    // Composition must not publish old city/viewport geometry after lifecycle changes.
    let composing = VectorMapSource(networkEnabled: false, cache: cache)
    composing.begin(city: city, preloaded: [id: parsed!]); composing.update([placement])
    expect(composing.map == nil, "vector composition is deferred off the animation thread")
    composing.stop()
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(composing.map == nil && composing.paths.isEmpty, "stopped source rejects queued geometry")
    composing.begin(city: city, preloaded: [id: parsed!]); composing.update([placement])
    let replacement = MapCity.all.first { $0.name == "Paris" }!
    composing.begin(city: replacement, preloaded: [id: parsed!]); composing.update([placement])
    waitUntil { composing.update([placement]); return composing.complete }
    expect(composing.map?.name == replacement.name && !composing.paths.isEmpty, "replacement visit publishes only its own prepared paths")
    composing.update([missingPlacement])
    expect(composing.map?.name == replacement.name && !composing.complete, "incomplete viewport keeps previous complete geometry")
    composing.stop()

    let defaultsName = "screensavers.vector-tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: defaultsName)!
    defer { defaults.removePersistentDomain(forName: defaultsName) }
    let store = SettingsStore(.cityDrift, defaults: defaults)
    let legacy = Data(#"{"mapStyle":"lines","speed":7,"palette":"blueprint"}"#.utf8)
    defaults.set(legacy, forKey: "settings.v2")
    expect(store.value.mapStyle == .online && store.value.speed == 7 && store.value.palette == .blueprint, "upgrade previous default to online and preserve appearance")
    var offline = store.value; offline.mapStyle = .lines; store.value = offline
    expect(store.value.mapStyle == .lines, "explicit offline selection remains offline on subsequent reads")
    store.reset()
    defaults.set(["Paris", "Boston", "Tokyo"], forKey: "recentCities")
    let starters = StarterMaps.load(url: URL(fileURLWithPath: "Assets/StarterMaps/streets.json"))
    let sceneTransport = MockTransport()
    let scene = CityDriftScene(store: store, starterMaps: starters, vectorCache: VectorMapSource.makeCache(directory: temp.appendingPathComponent("scene")), vectorTransport: sceneTransport)
    let root = CALayer(); root.contentsScale = 2
    let size = CGSize(width: 2560, height: 1440)
    expect(!["Paris", "Boston", "Tokyo"].contains(scene.city.name), "cold online startup selects a fresh worldwide destination")
    scene.start(); _ = scene.updateLayer(root, size: size, time: 0, date: Date())
    expect(scene.isAwaitingStartupMap && root.sublayers!.allSatisfy(\.isHidden), "online startup waits for cache before showing any bundled map")
    waitUntil { _ = scene.updateLayer(root, size: size, time: 0.01, date: Date()); return sceneTransport.calls.count == 2 }
    expect(sceneTransport.calls.count == 2, "online default fetches vectors with bounded concurrency")
    let sceneViewport = Mercator.vectorRenderSize(size)
    expect(sceneViewport.width == 1920 && CityVisitCache.initialTiles(city: scene.city, viewport: sceneViewport).count <= 54, "Retina vector viewport bounds tile requests without raster upscaling")
    expect((root.sublayers![2].contents as! CGImage).width == 3840, "vector map overlay remains Retina-sharp despite smaller geographic viewport")
    let firstPosition = root.sublayers![1].position
    let fallbackPosition = root.sublayers![0].position
    _ = scene.updateLayer(root, size: size, time: 10, date: Date())
    expect(root.sublayers![1].position == firstPosition, "cold vector camera holds its initial viewport until complete, so startup cache can be reused")
    expect(root.sublayers![0].position != fallbackPosition, "bundled fallback keeps moving while the network is unavailable")
    let firstCity = scene.city
    _ = scene.updateLayer(root, size: size, time: 242, date: Date())
    expect(scene.city != firstCity, "online scene tours the full city catalog")
    scene.apply(offline)
    let countBefore = sceneTransport.calls.count
    _ = scene.updateLayer(root, size: size, time: 245, date: Date())
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(sceneTransport.calls.count == countBefore && starters[scene.city] != nil, "switching to offline cancels online loading and selects bundled city")
    scene.stop()
    // Even the only cached city, recently shown and also bundled, wins startup.
    for tile in ids { cache.write(freshEntry, id: tile) }
    defaults.set([city.name], forKey: "recentCities")
    let variedTransport = MockTransport()
    let varied = CityDriftScene(store: store, starterMaps: starters, vectorCache: cache, vectorTransport: variedTransport)
    let variedRoot = CALayer()
    _ = varied.updateLayer(variedRoot, size: viewport, time: 0, date: Date())
    expect(variedRoot.sublayers!.allSatisfy(\.isHidden), "host layout before start cannot flash an offline city")
    varied.start()
    waitUntil {
        _ = varied.updateLayer(variedRoot, size: viewport, time: 10, date: Date())
        if varied.isAwaitingStartupMap {
            expect(variedRoot.sublayers!.allSatisfy(\.isHidden), "cache decoding and geometry composition keep bundled map hidden")
        }
        return !varied.isAwaitingStartupMap
    }
    expect(varied.city == city && variedTransport.calls.isEmpty, "recent complete cached city starts without network")
    expect(variedRoot.sublayers?.count == 3 && !(variedRoot.sublayers![0].sublayers ?? []).isEmpty, "cached vector opening has no offline crossfade")
    expect(!varied.isDisplayingBundledMap && !varied.displayedCityLabel.hasSuffix("*"), "cached bundled-city name does not get an asterisk")
    expect(variedRoot.sublayers![0].opacity == 0 && variedRoot.sublayers![2].opacity == 1, "ready cached geometry starts transparent with readable attribution")
    _ = varied.updateLayer(variedRoot, size: viewport, time: 10.6, date: Date())
    expect(abs(variedRoot.sublayers![0].opacity - 0.5) < 0.001, "cached vectors fade gently after readiness")
    _ = varied.updateLayer(variedRoot, size: viewport, time: 11.2, date: Date())
    expect(variedRoot.sublayers![0].opacity == 1, "cached vectors finish the startup fade")
    _ = varied.updateLayer(variedRoot, size: viewport, time: 242, date: Date())
    expect(varied.city != city, "warm startup still tours new destinations")
    varied.stop()
    let resizing = CityDriftScene(store: store, starterMaps: starters, vectorCache: cache, vectorTransport: MockTransport())
    let resizingRoot = CALayer(); resizing.start()
    _ = resizing.updateLayer(resizingRoot, size: viewport, time: 0, date: Date())
    waitUntil { resizing.city == city }
    expect(resizing.isAwaitingStartupMap, "warm selection awaits geometry publication")
    waitUntil {
        _ = resizing.updateLayer(resizingRoot, size: CGSize(width: 1800, height: 1000), time: 0, date: Date())
        return !resizing.isAwaitingStartupMap
    }
    expect(!resizing.isAwaitingStartupMap && resizing.isDisplayingBundledMap, "resize during warm startup falls back after a larger cache miss")
    resizing.stop()
    let noResourcesTransport = MockTransport()
    let noResources = CityDriftScene(store: store, starterMaps: .empty, tileTransport: noResourcesTransport, vectorTransport: noResourcesTransport)
    noResources.apply(offline); noResources.start()
    _ = noResources.updateLayer(CALayer(), size: size, time: 0, date: Date())
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    expect(noResourcesTransport.calls.isEmpty, "explicit offline mode never downloads, even if bundled resources are missing")
    noResources.stop()
    checkVectorTileJoins(directory: temp.appendingPathComponent("joins"))
    checkTopEdge(directory: temp.appendingPathComponent("top-edge"), store: store)
    for style in [MapStyle.online, .traditional] {
        checkDelayedMapEdges(directory: temp.appendingPathComponent("edges-"+style.rawValue), store: store, style: style)
    }
}

/// The two adjacent tiles include buffer geometry that belongs to the neighbor.
/// A single transparent overlay could leak that extra ink across their shared cut.
private func checkVectorTileJoins(directory: URL) {
    let city = MapCity("Fixture", "Offline", 0, 0)
    let center = Mercator.point(latitude: 0, longitude: 0, zoom: city.zoom)
    let x = Int(center.x / 256), y = Int(center.y / 256)
    let placements = (0...1).flatMap { dy in (0...1).map { dx in
        TilePlacement(id: TileID(z: city.zoom, x: x+dx, y: y+dy)!, x: x+dx, y: y+dy)
    } }
    func rectangle(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> [CGPoint] {
        [CGPoint(x:x, y:y), CGPoint(x:x+width, y:y), CGPoint(x:x+width, y:y+height),
         CGPoint(x:x, y:y+height), CGPoint(x:x, y:y)]
    }
    let water = VectorTile.Feature(layer: "ocean", kind: "water", name: "", type: 3,
                                   paths: [rectangle(0, 0, 256, 256)])
    let buffer = VectorTile.Feature(layer: "streets", kind: "primary", name: "", type: 2,
        paths: [[CGPoint(x:259, y:0), CGPoint(x:259, y:256)], [CGPoint(x:0,y:259), CGPoint(x:256,y:259)]])
    var tiles = Dictionary(uniqueKeysWithValues: placements.map { ($0.id, VectorTile(features: [water])) })
    tiles[placements[0].id] = VectorTile(features: [water, buffer])
    let source = VectorMapSource(networkEnabled: false, cache: VectorMapSource.makeCache(directory: directory))
    source.begin(city: city, preloaded: tiles)
    for scale: CGFloat in [1, 1.25, 1.5, 2, 1] {
        let previous = source.revision
        source.configure(settings: SaverSettings(), ink: .black, scale: scale)
        waitUntil { source.update(placements); return source.revision > previous }
        guard let surface = source.surface else { expect(false, "adjoining tiles publish a surface"); continue }
        let c = bitmap(width: surface.image.width, height: surface.image.height)!
        c.setFillColor(NSColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
        c.draw(surface.image, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
        let pixels = c.data!.assumingMemoryBound(to: UInt8.self)
        let expected = Int(pixels[24*c.bytesPerRow+24*4])
        var difference = 0
        for row in 8..<c.height-8 {
            for col in 8..<c.width-8 where abs(col-c.width/2) < 12 || abs(row-c.height/2) < 12 {
                difference = max(difference, abs(Int(pixels[row*c.bytesPerRow + col*4]) - expected))
            }
        }
        expect(expected < 250 && difference <= 1, "buffered geometry cannot bleed across horizontal or vertical tile cuts at \(scale)x (delta \(difference))")
    }
    source.stop()

    // Both tiles own the same street through the overlap. The center of a
    // road through a junction must be just as dark as the adjoining pavement.
    let crossing = VectorTile.Feature(layer: "streets", kind: "motorway", name: "", type: 2, paths: [
        [CGPoint(x: -4, y: 128), CGPoint(x: 260, y: 128)],
        [CGPoint(x: 128, y: -4), CGPoint(x: 128, y: 260)]
    ])
    let roads = Dictionary(uniqueKeysWithValues: placements.map { ($0.id, VectorTile(features: [crossing])) })
    let connected = VectorMapSource(networkEnabled: false, cache: VectorMapSource.makeCache(directory: directory))
    connected.begin(city: city, preloaded: roads)
    defer { connected.stop() }
    for scale: CGFloat in [1, 1.3, 1.75, 2, 6] {
        let previous = connected.revision
        connected.configure(settings: SaverSettings(), ink: .black, scale: scale)
        waitUntil { connected.update(placements); return connected.revision > previous }
        guard let surface = connected.surface else { expect(false, "street crossing has a surface"); continue }
        let c = bitmap(width: surface.image.width, height: surface.image.height)!
        c.draw(surface.image, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
        let pixels = c.data!.assumingMemoryBound(to: UInt8.self)
        func ink(_ x: Int, _ y: Int) -> Int { Int(pixels[y*c.bytesPerRow + x*4]) }
        let x = c.width / 4, y = c.height / 4
        let row = (y-1...y+1).min { ink(x+30, $0) < ink(x+30, $1) }!
        let column = (x-1...x+1).min { ink($0, y+30) < ink($1, y+30) }!
        let worst = (-8...8).map { max(ink(c.width / 2 + $0, row), ink(column, c.height / 2 + $0)) }.max()!
        expect(worst < 32, "no break in either street crossing at \(scale)x, including the capped surface")
    }
}

/// Cross an edge one frame after initial coverage. Stall the incoming column,
/// then release it and verify the actual presentation transform on every tick.
private func checkDelayedMapEdges(directory: URL, store: SettingsStore, style: MapStyle) {
    let city = MapCity("Fixture", "Offline", 0, 0)
    let size = CGSize(width: 510, height: 230)
    let vector = style == .online
    let cache = vector ? VectorMapSource.makeCache(directory: directory) : TileCache(directory: directory)
    let bytes = vector ? syntheticVectorTile() : tilePNG()
    let entry = CachePolicy.entry(data: bytes, response: response(200, ["Cache-Control":"max-age=3600"]), now: Date())!
    let ids = CityVisitCache.initialTiles(city: city, viewport: size)
    for id in ids { cache.write(entry, id: id) }
    let transport = MockTransport()
    let scene = CityDriftScene(store: store, city: city, starterMaps: .empty,
                               tileCache: cache, tileTransport: transport, vectorCache: cache, vectorTransport: transport)
    var settings = SaverSettings(); settings.mapStyle = style; settings.speed = 0
    scene.apply(settings); scene.start()
    defer { scene.stop() }
    let root = CALayer(); root.bounds = CGRect(origin:.zero, size:size)
    func render(_ tick: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        _ = scene.updateLayer(root, size: root.bounds.size, time: tick, date: Date())
        CATransaction.commit()
    }
    func coverage() -> CGRect {
        let map = root.sublayers![vector ? 0 : 1]
        let frames = (map.sublayers ?? []).filter { !vector || $0.name == "vector-surface" }
        return frames.reduce(CGRect.null) { $0.union($1.convert($1.bounds, to: root)) }
    }
    waitUntil { render(0); return !scene.isAwaitingStartupMap && !coverage().isNull }
    render(2)
    expect(transport.calls.isEmpty && coverage().contains(root.bounds), "\(style) starts with exactly the complete cached viewport")
    settings.speed = 16; scene.apply(settings)
    render(2.07)
    waitUntil { transport.calls.count == 1 }
    expect(transport.calls.count == 1, "\(style) requests only the entering column in the active city")
    var covered = true
    let initial = root.sublayers![vector ? 0 : 1].position
    for tick in 1...90 {
        render(2.07 + Double(tick)/30)
        covered = covered && coverage().insetBy(dx:-0.001,dy:-0.001).contains(root.bounds)
    }
    expect(covered, "\(style) does not pan beyond the last complete map during a three-second delay")
    let oldPosition = root.sublayers![vector ? 0 : 1].position
    expect(abs(initial.y - oldPosition.y) > 1, "\(style) continues along the covered axis while waiting for a column")
    expect(transport.calls.count == 1, "\(style) keeps a stable request set while the incoming column is late")
    guard let call = transport.calls.first else { return }
    call.completion(bytes, response(200, ["Content-Type":vector ? "application/vnd.mapbox-vector-tile" : "image/png", "Cache-Control":"max-age=3600"]),nil)
    waitUntil { render(5.08); return coverage().width > 512 }
    render(5.12)
    let delta = oldPosition.x - root.sublayers![vector ? 0 : 1].position.x
    expect(coverage().width > 512 && delta > 0 && delta < 4, "\(style) resumes after publication without jumping over stalled time")
    if vector {
        root.bounds = CGRect(x: 0, y: 0, width: 1380, height: 780)
        root.contentsScale = 1.5
        render(5.16)
        expect(coverage().insetBy(dx:-0.01,dy:-0.01).contains(root.bounds), "larger display stays completely covered while new vector data is pending")
        waitUntil { transport.calls.count == 3 }
        guard transport.calls.count == 3 else { expect(false, "resize starts two bounded requests"); return }
        // The second request fails first. The other tile may still arrive
        // during backoff, but it cannot replace the last complete surface.
        let oldSurface = root.sublayers![0].sublayers?.first
        transport.calls[2].completion(nil, response(503, ["Retry-After":"120"]), nil)
        transport.calls[1].completion(bytes, response(200, ["Content-Type":"application/vnd.mapbox-vector-tile"]), nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        var safe = true
        for frame in 1...900 {
            render(5.16 + Double(frame)/15)
            safe = safe && coverage().insetBy(dx:-0.01,dy:-0.01).contains(root.bounds)
        }
        expect(safe && root.sublayers![0].sublayers?.first === oldSurface, "a partial response after a 503 keeps the complete surface through backoff")
        expect(transport.calls.count == 3, "waiting on a failed viewport does not poll, retry or request other cities")
    }
    expect(transport.calls.filter { !$0.token.cancelled }.count <= 3, "one completed request plus at most two active map requests")
}

/// A row enters at the top on a Retina display. Receiving just half the row
/// must not expose it, even if composition runs while the other half is late.
private func checkTopEdge(directory: URL, store: SettingsStore) {
    let city = MapCity("Rows", "Offline", 0, 0)
    let size = CGSize(width: 380, height: 239)
    let cache = VectorMapSource.makeCache(directory: directory)
    let water = message(3, layer("ocean", type: 3, kind: "water",
        geometry: [9,0,0,26,8192,0,0,8192,8191,0,15]))
    let headers = ["Cache-Control":"max-age=3600", "Content-Type":"application/vnd.mapbox-vector-tile"]
    let entry = CachePolicy.entry(data: water, response: response(200, headers), now: Date())!
    for id in CityVisitCache.initialTiles(city: city, viewport: size) { cache.write(entry, id: id) }
    let transport = MockTransport()
    let scene = CityDriftScene(store: store, city: city, starterMaps: .empty, vectorCache: cache, vectorTransport: transport)
    var settings = SaverSettings(); settings.labels = false; settings.speed = 0
    scene.apply(settings); scene.start()
    defer { scene.stop() }
    let root = CALayer(); root.bounds = CGRect(origin: .zero, size: size); root.contentsScale = 2
    func draw(_ time: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        _ = scene.updateLayer(root, size: size, time: time, date: Date())
        CATransaction.commit()
    }
    waitUntil { draw(0); return !scene.isAwaitingStartupMap }
    draw(2)
    let starter = root.sublayers![0]
    guard let first = starter.sublayers?.first else { expect(false, "top-edge fixture has a surface"); return }
    settings.speed = 16; scene.apply(settings)
    let initialX = starter.position.x
    for i in 1...60 { draw(2 + Double(i)/30) }
    waitUntil { transport.calls.count == 2 }
    guard transport.calls.count == 2 else { expect(false, "only the entering top row is requested"); return }
    transport.calls[1].completion(water, response(200,headers),nil)
    RunLoop.main.run(until: Date().addingTimeInterval(0.04))
    for i in 61...120 { draw(2 + Double(i)/30) }
    expect(starter.sublayers?.first === first && transport.calls.count == 2, "partial row retains complete previous map and request set")
    expect(abs(starter.position.x - initialX) > 40, "an incomplete top row still allows horizontal drift")
    func checkPixels(_ label: String) {
        let c = bitmap(width: 760, height: 478)!
        c.scaleBy(x: 2, y: 2); root.render(in: c)
        let pixels = c.data!.assumingMemoryBound(to: UInt8.self)
        let reference = Int(pixels[200*c.bytesPerRow+50*4])
        var worst = 0
        // The top two device-pixel rows all the way out to both corners.
        for y in 0..<2 {
            for x in 0..<c.width { worst = max(worst, abs(Int(pixels[y*c.bytesPerRow + x*4])-reference)) }
        }
        expect(worst <= 2 && reference < 215, "no empty top strip \(label), including outermost pixels (delta \(worst))")
    }
    checkPixels("during delayed row")
    let beforeStall = starter.position
    var movingFrames = 0
    var lastCamera = beforeStall
    for frame in 1...600 {
        draw(6 + Double(frame)/30)
        let p = starter.position
        if hypot(p.x-lastCamera.x, p.y-lastCamera.y) > 0.001 { movingFrames += 1 }
        lastCamera = p
    }
    expect(movingFrames > 540 && transport.calls.count == 2, "an unavailable row keeps drifting within cached coverage without extra requests (\(movingFrames)/600)")
    checkPixels("after a 20-second outage")
    transport.calls[0].completion(water, response(200,headers),nil)
    waitUntil { draw(26.01); return starter.sublayers?.first !== first }
    expect(starter.sublayers?.first !== first, "complete new top row replaces the surface")
    expect(hypot(starter.position.x-lastCamera.x, starter.position.y-lastCamera.y) < 1, "late row publication cannot teleport the camera")
    checkPixels("after row swap")
}
