import AppKit

struct ShuffleSettings: Codable, Equatable {
    static var eligible:[SaverKind] {SaverKind.allCases.filter {$0 != .collectionShuffle && $0 != .commonplace}}
    var included:[String] = Self.eligible.map(\.rawValue)
    var secondsPerSaver = 180.0
    var selected:[SaverKind] {Self.eligible.filter {included.contains($0.rawValue)}}
    func sanitized() -> Self {
        var s=self;s.included=selected.map(\.rawValue)
        if s.included.isEmpty {s.included=[SaverKind.diagonals.rawValue]}
        s.secondsPerSaver=artClamp(secondsPerSaver,30,1800,180);return s
    }
    init() {}
    init(from decoder:Decoder) throws {
        self.init();let c=try decoder.container(keyedBy:CodingKeys.self)
        included=(try? c.decode([String].self,forKey:.included)) ?? included
        secondsPerSaver=(try? c.decode(Double.self,forKey:.secondsPerSaver)) ?? secondsPerSaver
    }
}

/// Known in-process scenes only. Stop the outgoing scene before creating its
/// successor, so City Drift never requests a future viewport and work cannot overlap.
final class CollectionShuffleScene:SaverScene {
    typealias Factory=(SaverKind)->SaverScene
    private let factory:Factory
    private let settingsFor:(SaverKind)->SaverSettings
    private var settings=ShuffleSettings()
    private var selection=ShuffleSettings.eligible
    private var clock=MotionClock()
    private var running=false
    private var bag:[SaverKind]=[]
    private var active:SaverScene?
    private(set) var activeKind:SaverKind?
    private var activeLayer=CALayer()
    private var began=0.0
    private var fallback:CGContext?
    init(factory:@escaping Factory={SceneFactory.make($0,store:SettingsStore($0))}, settings:@escaping(SaverKind)->SaverSettings={SettingsStore($0).value}) {self.factory=factory;self.settingsFor=settings}
    func start() {running=true;clock.pause()}
    func stop() {running=false;clock.pause();active?.stop();active=nil;activeKind=nil;activeLayer.removeFromSuperlayer();activeLayer=CALayer();fallback=nil}
    func apply(_ value:SaverSettings) {
        let next=value.shuffle.sanitized()
        if next.included != settings.included {
            selection = next.selected
            bag = []
            if let activeKind, !selection.contains(activeKind) {
                active?.stop(); active = nil; self.activeKind = nil
                activeLayer.removeFromSuperlayer(); activeLayer = CALayer(); fallback = nil
            }
        }
        settings=next
    }
    private func advance(_ time:Double) {
        guard running else {return};clock.step(now:time,speed:1,maximumStep:.infinity)
        guard active == nil || clock.elapsed-began>=settings.secondsPerSaver else {return}
        if selection.count == 1, active != nil { return }
        let previous=activeKind;active?.stop();active=nil;activeLayer.removeFromSuperlayer();activeLayer=CALayer();fallback=nil
        if bag.isEmpty {
            bag=selection.shuffled()
            if bag.count>1,bag.last == previous {bag.swapAt(0,bag.count-1)}
        }
        guard let next=bag.popLast() else {return}
        let scene=factory(next);scene.apply(settingsFor(next));scene.start();active=scene;activeKind=next;began=clock.elapsed
    }
    func updateLayer(_ root:CALayer,size:CGSize,time:Double,date:Date) -> Bool {
        advance(time);root.backgroundColor=NSColor.black.cgColor;root.masksToBounds=true
        guard let active else {return true}
        if activeLayer.superlayer !== root {root.addSublayer(activeLayer)}
        activeLayer.frame=CGRect(origin:.zero,size:size);activeLayer.contentsScale=root.contentsScale;activeLayer.masksToBounds=true
        // Every selection enters gently; the former scene has already cancelled work.
        activeLayer.opacity=Float(min(1,max(0,(clock.elapsed-began)/0.8)))
        if !active.updateLayer(activeLayer,size:size,time:time,date:date) {
            let pixels=DiagonalsScene.renderSize(size,scale:root.contentsScale)
            if fallback?.width != Int(pixels.width) || fallback?.height != Int(pixels.height) {fallback=bitmap(width:Int(pixels.width),height:Int(pixels.height))}
            if let fallback {active.draw(in:fallback,size:pixels,time:time,date:date);activeLayer.contents=fallback.makeImage()}
        }
        return true
    }
    func draw(in context:CGContext,size:CGSize,time:Double,date:Date) {
        advance(time);context.setFillColor(NSColor.black.cgColor);context.fill(CGRect(origin:.zero,size:size));active?.draw(in:context,size:size,time:time,date:date)
    }
    deinit {active?.stop()}
}

enum SceneFactory {
    static func make(_ kind:SaverKind,store:SettingsStore,networkEnabled:Bool=true,isPreview:Bool=false) -> SaverScene {
        switch kind {
        case .worldClockRoom:return WorldClockScene()
        case .cityDrift:return CityDriftScene(store:store,networkEnabled:networkEnabled)
        case .voxelCosmos:return VoxelCosmosScene()
        case .paperSky:return PaperSkyScene()
        case .dapple:return DappleScene()
        case .flourish:return FlourishScene()
        case .lattice:return LatticeScene()
        case .strawberryFieldsForever:return StrawberryFieldsScene()
        case .goodResearchTakesTime:return GoodResearchScene()
        case .yearsInBloom:return YearsInBloomScene()
        case .commonplace:return CommonplaceScene(persistHistory:!isPreview)
        case .diagonals:return DiagonalsScene()
        case .collectionShuffle:
            return CollectionShuffleScene(factory:{ kind in make(kind,store:SettingsStore(kind),networkEnabled:networkEnabled,isPreview:isPreview) })
        }
    }
}
