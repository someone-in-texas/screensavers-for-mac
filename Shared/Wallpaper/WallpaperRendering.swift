import AppKit

/// Only adapters know scene-specific state. The handoff, desktop transition,
/// storage and opt-in policy remain unchanged as more scenes adopt this protocol.
protocol WallpaperRenderer: AnyObject {
    var allowsMotion: Bool { get }
    func present(_ layer: CALayer, size: CGSize, offset: Double)
    func image(size: CGSize, offset: Double) -> CGImage?
    func stop()
}

enum WallpaperRenderers {
    static func make(_ checkpoint: WallpaperCheckpoint) -> WallpaperRenderer? {
        guard checkpoint.isValid else { return nil }
        switch checkpoint.kind {
        case SaverKind.diagonals.rawValue:
            guard let state = try? JSONDecoder().decode(DiagonalWallpaperState.self, from: checkpoint.state) else { return nil }
            return DiagonalWallpaperRenderer(state)
        default: return nil
        }
    }
}

final class DiagonalWallpaperRenderer: WallpaperRenderer {
    let state: DiagonalWallpaperState
    private let scene = DiagonalsScene()
    var allowsMotion: Bool { !state.settings.reducedMotion && state.speed > 0 }
    init(_ state: DiagonalWallpaperState) {
        self.state = state
        var settings = SaverSettings(); settings.diagonals = state.settings; scene.apply(settings)
    }
    func present(_ layer: CALayer, size: CGSize, offset: Double) {
        _ = scene.present(layer, size: size, elapsed: state.elapsed + max(0, offset) * state.speed)
    }
    func image(size: CGSize, offset: Double) -> CGImage? {
        let pixels = DiagonalsScene.renderSize(size, scale: 1)
        guard let context = bitmap(width: Int(pixels.width), height: Int(pixels.height)) else { return nil }
        scene.render(in: context, size: pixels, elapsed: state.elapsed + max(0, offset) * state.speed)
        return context.makeImage()
    }
    func stop() { scene.stop() }
    deinit { stop() }
}
