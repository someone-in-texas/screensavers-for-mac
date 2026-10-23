import AppKit
let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
let output=CommandLine.arguments.dropFirst().first ?? "build/diagonals/round-1"
try FileManager.default.createDirectory(atPath:output,withIntermediateDirectories:true)
for (i,preset) in DiagonalPreset.builtins.enumerated() {
    let scene=DiagonalsScene();var settings=SaverSettings();settings.diagonals=preset.settings;scene.apply(settings);scene.start()
    let size=CGSize(width:1200,height:800),c=bitmap(width:1200,height:800)!
    scene.draw(in:c,size:size,time:0,date:Date(timeIntervalSince1970:0))
    let rep=NSBitmapImageRep(cgImage:c.makeImage()!);try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(output)/\(i)-\(preset.name).png"));scene.stop()
}

if CommandLine.arguments.contains("--final") {
    for index in [0,2,3,6,9,13] {
        for size in [CGSize(width:280,height:180),CGSize(width:700,height:1100),CGSize(width:1800,height:700)] {
            let scene=DiagonalsScene();var settings=SaverSettings();settings.diagonals=DiagonalPreset.builtins[index].settings;scene.apply(settings);scene.start()
            let c=bitmap(width:Int(size.width),height:Int(size.height))!;scene.draw(in:c,size:size,time:0,date:Date())
            let rep=NSBitmapImageRep(cgImage:c.makeImage()!);try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(output)/size-\(index)-\(Int(size.width))x\(Int(size.height)).png"));scene.stop()
        }
    }
}
if CommandLine.arguments.contains("--motion") {
    for index in [0,2,3,5,9] {
        let scene=DiagonalsScene();var s=SaverSettings();s.diagonals=DiagonalPreset.builtins[index].settings;scene.apply(s);scene.start()
        let size=CGSize(width:900,height:600),c=bitmap(width:900,height:600)!
        for frame in 0...360 {
            scene.draw(in:c,size:size,time:Double(frame)/30,date:Date(timeIntervalSince1970:0))
            if [0,30,90,180,360].contains(frame) {let rep=NSBitmapImageRep(cgImage:c.makeImage()!);try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(output)/motion-\(index)-\(frame).png"))}
        };scene.stop()
    }
}
let suite="diagonals.review.\(UUID().uuidString)";let defaults=UserDefaults(suiteName:suite)!;defer {defaults.removePersistentDomain(forName:suite)}
let controller=DiagonalsConfiguration(store:SettingsStore(.diagonals,defaults:defaults)) {_ in}
controller.prepareForPresentation();controller.window?.makeKeyAndOrderFront(nil)
RunLoop.main.run(until:Date().addingTimeInterval(1))
if let view=controller.window?.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
    view.cacheDisplay(in:view.bounds,to:rep);try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(output)/options.png"))
}
if CommandLine.arguments.contains("--ui") {app.setActivationPolicy(.regular);app.activate(ignoringOtherApps:true);app.run()}
controller.dismiss(returnCode:.cancel)
