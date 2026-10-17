import AppKit

/// Bounded deterministic envelopes, not process RSS or GPU/energy measurements.
func runResourceSoakTests(cycles: Int = 12) {
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let scene = YearsInBloomScene(seed:42), root = CALayer()
    func count(_ layer: CALayer) -> Int { 1 + (layer.sublayers ?? []).reduce(0) { $0 + count($1) } }
    var baseline: [Int: (layers: Int, bytes: Int, jobs: Int)] = [:]
    for cycle in 0..<cycles {
        autoreleasepool {
            let variant = cycle % 4, seed = UInt64(42 + variant)
            let size = variant % 2 == 0 ? CGSize(width:640,height:400) : CGSize(width:400,height:700)
            root.contentsScale = variant < 2 ? 1:2
            var settings = SaverSettings()
            settings.bloom.fixedSeedEnabled = true; settings.bloom.seed = seed
            settings.bloom.plant = .oak;settings.bloom.layout = .specimen
            settings.bloom.palette = variant % 2 == 0 ? .botanical:.moonlit
            scene.stop(); scene.apply(settings); scene.start()
            for tick in 0..<160 { _ = scene.updateLayer(root,size:size,time:Double(cycle*1000+tick),date:date) }
            // Painting preparation uses a wall-time slice per frame. Drain at a
            // fixed logical instant so machine load cannot change the envelope.
            for _ in 0..<5000 where scene.pendingPaintingCount > 0 {
                _ = scene.updateLayer(root,size:size,time:Double(cycle*1000+159),date:date)
            }
            let context = "Bloom seed=\(seed) viewport=\(size) scale=\(root.contentsScale) cycle=\(cycle) stop/apply/start/update"
            expect(scene.pendingPaintingCount == 0, "preparation completes within bounded calls: \(context)")
            let sample = (layers:count(root),bytes:scene.paintingCacheBytes,jobs:scene.pendingPaintingCount)
            if let previous = baseline[variant] {
                expect(sample.layers == previous.layers && sample.bytes <= previous.bytes && sample.jobs == previous.jobs, "resource envelope after warm-up: \(context)")
            } else { baseline[variant] = sample }
            expect(sample.bytes <= 24*1024*1024 && scene.activePaintingBytes <= 24*1024*1024, "painting byte limits: \(context)")
            let misses = scene.paintingCacheMisses
            scene.apply(settings)
            _ = scene.updateLayer(root,size:size,time:Double(cycle*1000+159),date:date)
            expect(scene.paintingCacheMisses == misses,"unchanged settings reuse paintings: \(context)")
            scene.stop()
            let years = scene.simulatedYears, jobs = scene.pendingPaintingCount
            _ = scene.updateLayer(root,size:size,time:Double(cycle*1000+999),date:date)
            expect(scene.simulatedYears == years && scene.pendingPaintingCount == jobs,"stopped work stays suspended: \(context)")
            scene.start()
            _ = scene.updateLayer(root,size:size,time:Double(cycle*1000+999),date:date)
            expect(scene.simulatedYears == years,"restart excludes inactive time: \(context)")
            scene.stop()
        }
    }
    print("Resource soak: \(cycles) Bloom cycles; warm envelopes \(baseline.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.layers) layers / \($0.value.bytes) bytes / \($0.value.jobs) jobs" }.joined(separator: ", "))")
    // Alternate scene ownership on one host layer and prove obsolete scenes release.
    let host = CALayer()
    for cycle in 0..<cycles {
        weak var released: AnyObject?
        autoreleasepool {
            let scene: SaverScene = cycle % 2 == 0 ? YearsInBloomScene(seed:42) : CommonplaceScene(seed:42,archive:nil)
            released = scene
            host.sublayers?.forEach { $0.removeFromSuperlayer() }
            scene.apply(SaverSettings());scene.start()
            _ = scene.updateLayer(host,size:CGSize(width:640,height:400),time:0,date:date)
            scene.stop()
        }
        expect(released == nil,"scene ownership releases after alternating host cycle \(cycle), seed=42, 640x400")
    }
    host.sublayers?.forEach { $0.removeFromSuperlayer() }
    let suite = "screensavers.resource-soak.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName:suite)!
    defer { defaults.removePersistentDomain(forName:suite) }
    for cycle in 0..<cycles {
        weak var releasedController: NSWindowController?
        weak var releasedWindow: NSWindow?
        autoreleasepool {
            let kind: SaverKind = cycle % 2 == 0 ? .lattice:.yearsInBloom
            let store = SettingsStore(kind,defaults:defaults)
            let panel: NSWindowController & SaverConfiguration = kind == .lattice
                ? ConfigurationController(store:store,changed:{ _ in }) : BloomConfiguration(store:store,changed:{ _ in })
            releasedController = panel;releasedWindow = panel.window
            panel.prepareForPresentation();panel.window?.orderFront(nil)
            panel.dismiss(returnCode:.cancel)
        }
        expect(releasedController == nil && releasedWindow == nil,"Options controller, window and observers release after cycle \(cycle)")
    }
    print("Resource ownership: \(cycles) scene switches and \(cycles) Options owners released")
}
