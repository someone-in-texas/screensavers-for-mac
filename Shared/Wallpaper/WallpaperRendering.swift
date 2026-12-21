import AppKit

protocol WallpaperRenderer: AnyObject {
    var allowsMotion: Bool { get }
    func present(_ layer: CALayer, size: CGSize, offset: Double)
    func image(size: CGSize, scale: CGFloat, offset: Double) -> CGImage?
    func stop()
}

extension WallpaperRenderer {
    func image(size: CGSize, offset: Double) -> CGImage? { image(size: size, scale: 1, offset: offset) }
}

enum WallpaperRenderers {
    static func make(_ checkpoint: WallpaperCheckpoint) -> WallpaperRenderer? {
        checkpoint.artwork?.makeRenderer()
    }

    static func pixels(_ size: CGSize, scale: CGFloat) -> CGSize {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0, scale.isFinite else { return .zero }
        let factor = min(max(1, scale), 4096 / max(1, size.width, size.height))
        return CGSize(width: max(1, floor(size.width * factor)), height: max(1, floor(size.height * factor)))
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
    func image(size: CGSize, scale: CGFloat, offset: Double) -> CGImage? {
        let pixels = WallpaperRenderers.pixels(size, scale: scale)
        guard let context = bitmap(width: Int(pixels.width), height: Int(pixels.height)) else { return nil }
        scene.render(in: context, size: pixels, elapsed: state.elapsed + max(0, offset) * state.speed)
        return context.makeImage()
    }
    func stop() { scene.stop() }
    deinit { stop() }
}

/// A dedicated instance of the original scene paints both transition and still.
/// It never starts its own clock. Time is an absolute offset from the checkpoint.
final class LayerWallpaperRenderer: WallpaperRenderer {
    let allowsMotion: Bool
    private var scene: SaverScene?
    private let canvas = CALayer()

    init(scene: SaverScene, allowsMotion: Bool) {
        self.scene = scene
        self.allowsMotion = allowsMotion
        canvas.masksToBounds = true
    }

    private func draw(size: CGSize, scale: CGFloat, offset: Double) {
        canvas.contentsScale = scale
        canvas.frame = CGRect(origin: .zero, size: size)
        _ = scene?.updateLayer(canvas, size: size, time: min(1, max(0, offset)), date: Date(timeIntervalSince1970: 0))
    }

    func present(_ layer: CALayer, size: CGSize, offset: Double) {
        guard scene != nil else { return }
        if canvas.superlayer !== layer { layer.addSublayer(canvas) }
        draw(size: size, scale: layer.contentsScale, offset: offset)
    }

    func image(size: CGSize, scale: CGFloat, offset: Double) -> CGImage? {
        let pixels = WallpaperRenderers.pixels(size, scale: scale)
        guard let c = bitmap(width: Int(pixels.width), height: Int(pixels.height)),
              size.width > 0, size.height > 0, scene != nil else { return nil }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        draw(size: size, scale: scale, offset: offset)
        c.scaleBy(x: pixels.width / size.width, y: pixels.height / size.height)
        canvas.render(in: c)
        return c.makeImage()
    }

    func stop() {
        scene?.stop(); scene = nil
        canvas.removeFromSuperlayer(); canvas.sublayers = nil
    }
    deinit { stop() }
}
