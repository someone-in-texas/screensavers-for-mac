import AppKit

/// One opaque, bounded image for the entire published viewport. MVT geometry can
/// extend into a neighbor's tile. Keep those points for joins and curved strokes,
/// but give each output pixel exactly one owner before moving the image in CA.
struct VectorMapSurface {
    let image: CGImage
    let frame: CGRect

    static func make(city: MapCity, placements: [TilePlacement], scale: CGFloat, background: CGColor,
                     layers: (TilePlacement) -> [CAShapeLayer]) -> Self? {
        guard let firstX = placements.map(\.x).min(), let lastX = placements.map(\.x).max(),
              let firstY = placements.map(\.y).min(), let lastY = placements.map(\.y).max() else { return nil }
        let columns = lastX - firstX + 1, rows = lastY - firstY + 1
        let center = Mercator.point(latitude: city.latitude, longitude: city.longitude, zoom: city.zoom)
        let frame = CGRect(x: CGFloat(firstX * 256) - center.x, y: center.y - CGFloat((lastY + 1) * 256),
                           width: CGFloat(columns * 256), height: CGFloat(rows * 256))
        // Integer tile strides ensure adjacent clips meet on pixel boundaries,
        // including nonintegral backing scales and capped ultrawide displays.
        let pixels = Mercator.mapRenderSize(frame.size, backingScale: max(1, scale))
        let stride = max(1, Int(floor(min(pixels.width / CGFloat(columns), pixels.height / CGFloat(rows)))))
        guard let c = bitmap(width: columns * stride, height: rows * stride) else { return nil }
        c.setFillColor(background)
        c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
        c.setLineCap(.round); c.setLineJoin(.round)
        for tile in placements {
            c.saveGState()
            // Clip in backing pixels. Antialias the artwork, never the cut.
            c.setShouldAntialias(false)
            c.clip(to: CGRect(x: (tile.x - firstX) * stride, y: (lastY - tile.y) * stride,
                              width: stride, height: stride))
            c.setShouldAntialias(true)
            c.scaleBy(x: CGFloat(stride) / 256, y: CGFloat(stride) / 256)
            c.translateBy(x: -frame.minX, y: -frame.minY)
            for shape in layers(tile) {
                guard let path = shape.path else { continue }
                if let fill = shape.fillColor {
                    c.setFillColor(fill); c.addPath(path); c.fillPath()
                }
                if let stroke = shape.strokeColor {
                    c.setLineWidth(shape.lineWidth); c.setStrokeColor(stroke)
                    c.addPath(path); c.strokePath()
                }
            }
            c.restoreGState()
        }
        guard let image = c.makeImage() else { return nil }
        return Self(image: image, frame: frame)
    }

    func layer() -> CALayer {
        let layer = CALayer()
        layer.name = "vector-surface"; layer.frame = frame; layer.contents = image
        layer.isOpaque = true
        layer.minificationFilter = .linear; layer.magnificationFilter = .linear
        layer.allowsEdgeAntialiasing = false; layer.edgeAntialiasingMask = []
        return layer
    }
}
