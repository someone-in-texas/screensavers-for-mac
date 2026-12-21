import AppKit

let wallpaperKinds: [SaverKind] = [.diagonals, .dapple, .flourish, .paperSky]

/// Render an actual moving scene at a reproducible, nontrivial point. A handoff
/// must reconstruct its final frame without retaining or consulting this scene.
func wallpaperFixture(_ kind: SaverKind, size: CGSize, scale: CGFloat = 1,
                      crossfade: Bool = false) -> (source: SaverScene & WallpaperSource, layer: CALayer) {
    let scene: SaverScene & WallpaperSource
    var options = SaverSettings()
    var frames = 50
    switch kind {
    case .dapple:
        scene = DappleScene()
        options.dapple.seedBehavior = .daily
        options.dapple.motion = .playground
        options.dapple.density = .full
        options.dapple.material = .ceramic
        options.dapple.speed = 1.27
    case .flourish:
        scene = FlourishScene(seed: UInt64.max - 237)
        options.flourish.speed = 2
        options.flourish.breeze = true
        options.flourish.palette = .midnight
        frames = crossfade ? 571 : 174
    case .paperSky:
        scene = PaperSkyScene(seed: UInt64.max - 491)
        options.paperSky.speed = 1.15
        options.paperSky.secondsPerView = 20
        frames = 94
    case .diagonals:
        scene = DiagonalsScene()
        options.diagonals.speed = 1
        frames = 1
    default: fatalError("Unsupported wallpaper test scene")
    }
    let layer = CALayer()
    layer.bounds = CGRect(origin: .zero, size: size)
    layer.masksToBounds = true; layer.contentsScale = scale
    scene.apply(options); scene.start()
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    for frame in 0...frames {
        if kind == .dapple && frame == 15 { options.dapple.events = false; scene.apply(options) }
        _ = scene.updateLayer(layer, size: size, time: Double(frame) * 0.25, date: date)
    }
    return (scene, layer)
}

private func pixelData(_ image: CGImage) -> Data { image.dataProvider!.data! as Data }

func runArtworkTests() {
    expect(Set(SaverKind.allCases.filter { $0.wallpaperStateType != nil }) == Set(wallpaperKinds),
           "the four supported savers are the entire 1.1 allowlist")
    for (kind, crossfade) in [(SaverKind.dapple, false), (.flourish, false), (.flourish, true), (.paperSky, false)] {
        autoreleasepool {
            let label = kind.title + (crossfade ? " crossfade" : "")
            let size = CGSize(width: kind == .dapple ? 640 : 368, height: 186)
            let (scene, sourceLayer) = wallpaperFixture(kind, size: size, scale: 2, crossfade: crossfade)
            let c = bitmap(width: Int(size.width) * 2, height: Int(size.height) * 2)!
            c.scaleBy(x: 2, y: 2); sourceLayer.render(in: c)
            let original = pixelData(c.makeImage()!)
            guard let checkpoint = scene.wallpaperCheckpoint(), let renderer = WallpaperRenderers.make(checkpoint) else {
                expect(false, "\(label) creates a usable checkpoint"); return
            }
            expect(checkpoint.kind == kind.rawValue && checkpoint.state.count <= WallpaperCheckpoint.maximumBytes, "\(label) is bounded")
            if let state = checkpoint.artwork as? DappleWallpaperState {
                expect(state.dots.count == 48 && state.initialEvents && !state.settings.events, "maximum Dapple field after changing events")
                let bad = DappleWallpaperState(settings: state.settings, seed: state.seed, initialEvents: true, aspect: state.aspect,
                                               elapsed: state.elapsed, remainder: 0, dots: Array(repeating: [1], count: 48))
                expect(bad.checkpoint() == nil, "invalid dot vectors rejected")
                let restored = DappleSimulation(wallpaper: state)
                expect(restored.dots == (scene as? DappleScene)?.simulation?.dots, "Dapple restores all active positions, velocities, events and static traits")
            }
            if let state = checkpoint.artwork as? PaperSkyWallpaperState {
                expect(state.from != state.to && state.blendTime > 0 && state.blendTime < 7, "Paper Sky fixture is mid-camera transition")
            }
            if let state = checkpoint.artwork as? FlourishWallpaperState {
                expect((state.fadingSeed != nil) == crossfade, "\(label) tracks the previous drawing only during a crossfade")
            }
            let first = pixelData(renderer.image(size: size, scale: 2, offset: 0)!)
            expect(original == first, "\(label) reconstructs the exact source frame at 2x")
            scene.stop(); sourceLayer.sublayers = nil
            expect(first == pixelData(renderer.image(size: size, scale: 2, offset: 0)!), "\(label) survives source teardown")
            let host = CALayer()
            host.contentsScale = 2
            for t in [0.03, 0.14, 0.38, 0.81] { renderer.present(host, size: size, offset: t) }
            let final = pixelData(renderer.image(size: size, scale: 2, offset: 1)!)
            expect(first != final, "\(label) continues motion during slowdown")
            let jumped = WallpaperRenderers.make(checkpoint)!
            expect(final == pixelData(jumped.image(size: size, scale: 2, offset: 1)!), "\(label) final frame is independent of dropped ticks")
            expect(first == pixelData(renderer.image(size: size, scale: 2, offset: 0)!), "\(label) seeking back to freeze is exact")
            renderer.stop(); jumped.stop()
            expect(host.sublayers?.isEmpty != false, "\(label) releases the transition layer on stop")
        }
    }
    var still = PaperSkySettings(); still.speed = 0
    let camera = PaperSkyScene.Camera.preset(.side)
    let fixed = PaperSkyWallpaperState(settings: still, seed: 1, elapsed: 0, from: camera, to: camera, blendTime: 7)
    expect(!fixed.makeRenderer().allowsMotion, "stationary Paper Sky freezes immediately")
    let invalid = PaperSkyWallpaperState(settings: still, seed: 1, elapsed: 0, from: camera, to: camera, blendTime: 9)
    expect(invalid.checkpoint() == nil, "invalid camera blend rejected")
    expect(FlourishWallpaperState(settings: .init(), seed: 3, paperSeed: 1, fadingSeed: nil, age: 400).checkpoint() == nil,
           "unbounded Flourish replay rejected")
}
