import AppKit
import Metal

func runVersionOneTests() {
    let renderer=DiagonalRenderer()
    let hasDevice=MTLCreateSystemDefaultDevice() != nil
    expect(!hasDevice || renderer != nil,"Diagonals Metal pipeline compiles when a device is available")
    if !hasDevice {print("Metal device unavailable: shader pixel checks skipped; settings, CPU fallback and lifecycle still tested.")}
    for preset in DiagonalPreset.builtins {
        expect(preset.settings == preset.settings.sanitized(),"curated Diagonals settings valid: \(preset.name)")
        let data=try! JSONEncoder().encode(DiagonalPresetFile(preset:preset))
        expect((try? DiagonalPresetFile.decode(data).preset)==preset,"portable preset round trip: \(preset.name)")
        for size in [CGSize(width:320,height:180),CGSize(width:180,height:320),CGSize(width:500,height:180)] {
            let image=renderer?.image(uniforms:DiagonalUniforms(preset.settings,size:size,time:3))
            if hasDevice {expect(image?.width==Int(size.width) && image?.height==Int(size.height),"actual Metal render: \(preset.name), \(size)")}
            if let image,let bytes=image.dataProvider?.data {let data=bytes as Data;let colors=Set(stride(from:0,to:data.count-4,by:64).map {Array(data[$0..<$0+3])});expect(colors.count>8,"composition has visible artwork: \(preset.name)")}
        }
    }
    for index in [0,2,3,5,9] {
        let preset=DiagonalPreset.builtins[index]
        let a=renderer?.image(uniforms:DiagonalUniforms(preset.settings,size:CGSize(width:320,height:180),time:0))?.dataProvider?.data as Data?
        let b=renderer?.image(uniforms:DiagonalUniforms(preset.settings,size:CGSize(width:320,height:180),time:12))?.dataProvider?.data as Data?
        if hasDevice {expect(a != b,"animated preset visibly moves: \(preset.name)")}
    }
    var extreme=DiagonalsSettings();extreme.angle = .nan;extreme.count = .infinity;extreme.width = -12;extreme.customColors=[]
    expect(extreme.sanitized().angle==DiagonalsSettings().angle && extreme.sanitized().width==0.25 && extreme.sanitized().colors.count>=2,"shader parameters recover to bounded finite values")
    let recovered=try! JSONDecoder().decode(DiagonalsSettings.self,from:Data(#"{"speed":0,"count":"bad","palette":"oceanDepths"}"#.utf8))
    expect(recovered.speed==0 && recovered.count==DiagonalsSettings().count && recovered.palette == .oceanDepths,"Diagonals recovers malformed fields independently")
    let good=try! JSONEncoder().encode(DiagonalPresetFile(preset:DiagonalPreset.builtins[0]))
    var object=try! JSONSerialization.jsonObject(with:good) as! [String:Any];object["version"]=2
    expect((try? DiagonalPresetFile.decode(try! JSONSerialization.data(withJSONObject:object)))==nil,"future preset versions rejected")
    object["version"]=1;object["url"]="file:///ignored"
    expect((try? DiagonalPresetFile.decode(try! JSONSerialization.data(withJSONObject:object)))==nil,"unknown import fields rejected")
    expect((try? DiagonalPresetFile.decode(Data(repeating:0,count:DiagonalPresetFile.maximumBytes+1)))==nil,"oversized preset rejected")
    let scene=DiagonalsScene(),context=bitmap(width:320,height:180)!,size=CGSize(width:320,height:180)
    var settings=SaverSettings();settings.diagonals.speed=0;scene.apply(settings);scene.start()
    scene.draw(in:context,size:size,time:1,date:Date());let first=context.makeImage()!.dataProvider!.data! as Data
    scene.draw(in:context,size:size,time:100,date:Date());expect(first==context.makeImage()!.dataProvider!.data! as Data,"zero-speed Diagonals is pixel-stable")
    settings.diagonals.speed=1;scene.apply(settings);scene.draw(in:context,size:size,time:101,date:Date());let elapsed=scene.elapsed;scene.stop()
    scene.draw(in:context,size:size,time:200,date:Date());expect(scene.elapsed==elapsed,"stopped Diagonals does not advance")
    scene.start();scene.draw(in:context,size:size,time:300,date:Date());expect(scene.elapsed==elapsed,"Diagonals restart excludes inactive time");scene.stop()
    let capped=DiagonalsScene.renderSize(CGSize(width:12000,height:3000),scale:2);expect(capped.width<=4096 && capped.height<=4096,"GPU surfaces are bounded")
    runShuffleTests()
    runVectorSurfaceTests()
}

private final class ShuffleProbe:SaverScene {
    var started=0,stopped=0,frames=0
    func start(){started+=1};func stop(){stopped+=1};func apply(_ settings:SaverSettings){}
    func draw(in context:CGContext,size:CGSize,time:Double,date:Date){frames+=1}
}
private func runShuffleTests() {
    var made:[ShuffleProbe]=[],order:[SaverKind]=[]
    let scene=CollectionShuffleScene(factory:{kind in
        expect(made.last == nil || made.last!.stopped>0,"shuffle stops outgoing before constructing next")
        let probe=ShuffleProbe();made.append(probe);order.append(kind);return probe
    },settings:{_ in SaverSettings()})
    var value=SaverSettings();value.shuffle.included=["cityDrift","diagonals","worldClockRoom"];value.shuffle.secondsPerSaver=30;scene.apply(value);scene.start()
    let c=bitmap(width:100,height:100)!,size=CGSize(width:100,height:100)
    for index in 0..<9 {scene.draw(in:c,size:size,time:Double(index*31),date:Date())}
    expect(order.count==9,"shuffle transitions at active dwell interval")
    for i in stride(from:0,to:order.count,by:3) {expect(Set(order[i..<i+3]).count==3,"every selected saver appears once per cycle")}
    expect(zip(order,order.dropFirst()).allSatisfy {$0 != $1},"shuffle avoids immediate repeat at cycle boundaries")
    scene.stop();let count=made.count;scene.draw(in:c,size:size,time:900,date:Date());expect(made.count==count,"stopped shuffle creates no work")
    scene.start();scene.draw(in:c,size:size,time:901,date:Date());expect(made.count==count+1,"shuffle resumes one scene")
    value.shuffle.included=["diagonals"];scene.apply(value);scene.draw(in:c,size:size,time:902,date:Date());let singleCount=made.count
    scene.draw(in:c,size:size,time:1200,date:Date());expect(made.count==singleCount && scene.activeKind == .diagonals,"single selection runs continuously")
    scene.stop()
    value.shuffle.included=["commonplace","collectionShuffle","unknown"];expect(value.shuffle.sanitized().selected == [.diagonals],"shuffle rejects recursion and AI-pack dependency; empty list has fallback")
}

private func runVectorSurfaceTests() {
    let city=MapCity.all[0],center=Mercator.point(latitude:city.latitude,longitude:city.longitude,zoom:city.zoom)
    let x=Int(center.x/256),y=Int(center.y/256)
    let placements=(y-2...y+2).flatMap {yy in (x-2...x+2).map {xx in TilePlacement(id:TileID(z:city.zoom,x:xx,y:yy)!,x:xx,y:yy)}}
    for scale:CGFloat in [1,2,1,1.5,2] {
        let shape=CAShapeLayer();shape.path=CGPath(rect:CGRect(x:-2000,y:-2000,width:4000,height:4000),transform:nil);shape.fillColor=NSColor(calibratedWhite:0.4,alpha:0.18).cgColor
        guard let surface=VectorMapSurface.make(city: city, placements: placements, scale: scale, background: NSColor.white.cgColor, layers: { _ in [shape] }) else {expect(false,"complete vector backing image exists");continue}
        expect(surface.image.width<=3840 && surface.image.height<=3840,"vector backing image bounded across display-scale changes")
        let root=CALayer();root.bounds=CGRect(x:0,y:0,width:520,height:360);root.backgroundColor=NSColor.white.cgColor
        let layer=surface.layer();layer.position.x+=260.37;layer.position.y+=180.23;root.addSublayer(layer)
        let c=bitmap(width:Int(520*scale),height:Int(360*scale))!;c.scaleBy(x:scale,y:scale);root.render(in:c)
        let bytes=c.data!.assumingMemoryBound(to:UInt8.self);var low=255,high=0
        for yy in 5..<c.height-5 {for xx in 5..<c.width-5 {let v=Int(bytes[yy*c.bytesPerRow+xx*4]);low=min(low,v);high=max(high,v)}}
        expect(high-low<=2,"single vector surface has no fractional grid at \(scale)x")
    }
}
