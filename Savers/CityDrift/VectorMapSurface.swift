import AppKit

/// Flatten one complete viewport's geometry into a single bounded backing image.
/// Core Animation's implicit raster cache can tile a large transformed shape tree;
/// fractional movement then exposes its internal tile edges on mixed-scale hosts.
/// Text remains in native layers above this surface.
struct VectorMapSurface {
    let image:CGImage
    let frame:CGRect
    static func make(layers:[CALayer],city:MapCity,placements:[TilePlacement],scale:CGFloat) -> Self? {
        guard !placements.isEmpty else {return nil}
        let center=Mercator.point(latitude:city.latitude,longitude:city.longitude,zoom:city.zoom)
        let left=CGFloat(placements.map(\.x).min()!*256)-center.x
        let right=CGFloat((placements.map(\.x).max()!+1)*256)-center.x
        let bottom=center.y-CGFloat((placements.map(\.y).max()!+1)*256)
        let top=center.y-CGFloat(placements.map(\.y).min()!*256)
        let frame=CGRect(x:left,y:bottom,width:right-left,height:top-bottom)
        let pixels=Mercator.mapRenderSize(frame.size,backingScale:max(1,scale))
        guard let c=bitmap(width:Int(ceil(pixels.width)),height:Int(ceil(pixels.height))) else {return nil}
        c.scaleBy(x:CGFloat(c.width)/frame.width,y:CGFloat(c.height)/frame.height)
        c.translateBy(x:-frame.minX,y:-frame.minY)
        let root=CALayer()
        for layer in layers where !(layer is CATextLayer) {root.addSublayer(layer)}
        root.render(in:c)
        layers.forEach {$0.removeFromSuperlayer()}
        guard let image=c.makeImage() else {return nil}
        return Self(image:image,frame:frame)
    }
    func layer() -> CALayer {
        let layer=CALayer();layer.name="vector-surface";layer.frame=frame;layer.contents=image
        layer.minificationFilter = .linear;layer.magnificationFilter = .linear
        layer.allowsEdgeAntialiasing=false;layer.edgeAntialiasingMask=[]
        return layer
    }
}
