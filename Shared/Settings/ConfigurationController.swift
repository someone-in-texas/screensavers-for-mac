import AppKit

/// Explicit panel presentation also works when hosted inside System Settings' sheet.
final class PickerColorWell: NSColorWell {
    override func mouseDown(with event: NSEvent) { showPanel() }
    override func accessibilityPerformPress() -> Bool { showPanel(); return true }
    private func showPanel() {
        activate(true)
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.makeKeyAndOrderFront(nil)
    }
}

final class ConfigurationWindow: NSWindow {
    var revealAlternate: (() -> Void)?
    var revertAndClose: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { revertAndClose?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { revertAndClose?() } else { super.keyDown(with: event) }
    }
    override func flagsChanged(with event: NSEvent) {
        if event.modifierFlags.contains(.option) { revealAlternate?() }
        super.flagsChanged(with:event)
    }
}

final class ConfigurationController: NSWindowController, SaverConfiguration, NSTextFieldDelegate {
    private let store: SettingsStore
    private let changed: (SaverSettings) -> Void
    private let preferredContentHeight: CGFloat
    private var session: OptionsSession
    private var layoutObserver: ConfigurationLayoutObserver?
    private weak var revertButton: NSButton?
    private let seedKeys = ["dappleSeed", "flourishSeed", "latticeSeed", "strawberrySeed", "researchSeed"]
    private var revealLore = false
    private var controls: [String: NSControl] = [:]
    init(store: SettingsStore, changed: @escaping (SaverSettings) -> Void) {
        self.store = store; self.changed = changed
        session = OptionsSession(store.value)
        preferredContentHeight = 45 + (store.kind == .worldClockRoom ? 400 : (store.kind == .collectionShuffle || store.kind == .dapple || store.kind == .flourish || store.kind == .lattice || store.kind == .strawberryFieldsForever || store.kind == .goodResearchTakesTime) ? 700 : store.kind == .voxelCosmos ? 650 : 610)
        super.init(window: ConfigurationWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 45 + (store.kind == .worldClockRoom ? 400 : (store.kind == .collectionShuffle || store.kind == .dapple || store.kind == .flourish || store.kind == .lattice || store.kind == .strawberryFieldsForever || store.kind == .goodResearchTakesTime) ? 700 : store.kind == .voxelCosmos ? 650 : 610)), styleMask: [.titled], backing: .buffered, defer: false))
        window?.title = store.kind.title
        window?.isReleasedWhenClosed = false
        revealLore = NSEvent.modifierFlags.contains(.option)
        (window as? ConfigurationWindow)?.revealAlternate = { [weak self] in
            guard let self, !self.revealLore,
                  self.store.kind == .goodResearchTakesTime || self.store.kind == .strawberryFieldsForever else {return}
            self.revealLore=true;self.build()
        }
        (window as? ConfigurationWindow)?.revertAndClose = { [weak self] in self?.cancelOperation(nil) }
        build()
        if let window { layoutObserver = ConfigurationLayoutObserver(window: window, preferredHeight: preferredContentHeight) }
    }
    required init?(coder: NSCoder) { nil }
    func prepareForPresentation() {
        guard let window, !window.isVisible, window.sheetParent == nil else { return }
        session = OptionsSession(store.value)
        revealLore = NSEvent.modifierFlags.contains(.option)
        build(preservingSeedInput: false)
    }
    private func build(preservingSeedInput: Bool = true) {
        guard let window, let content = window.contentView else { return }
        let scrollOffset = preservingSeedInput ? ConfigurationPanelLayout.distanceFromTop(in: window) : 0
        let seedInput = preservingSeedInput ? seedKeys.reduce(into: [String: String]()) { result, key in
            if let field = controls[key] { result[key] = field.stringValue }
        } : [:]
        content.subviews.forEach { $0.removeFromSuperview() }; controls.removeAll()
        var y: CGFloat = preferredContentHeight - 60
        let title = NSTextField(labelWithString: store.kind.title)
        title.font = .systemFont(ofSize: 21, weight: .semibold); title.frame = NSRect(x: 26, y: y, width: 390, height: 30)
        content.addSubview(title); y -= 45
        func row(_ label: String, _ key: String, _ control: NSControl) {
            let field = NSTextField(labelWithString: label); field.frame = NSRect(x: 28, y: y + 4, width: 150, height: 22)
            control.frame = NSRect(x: 190, y: y, width: 260, height: 28)
            control.identifier = NSUserInterfaceItemIdentifier(key)
            control.setAccessibilityLabel(label)
            control.target = self; control.action = #selector(update)
            content.addSubview(field); content.addSubview(control); controls[key] = control
            if let slider = control as? NSSlider {
                // Applying settings can rebuild a scene; commit once when dragging ends.
                slider.isContinuous = false
                addValueLabel(key: key, text: sliderValue(key, slider.doubleValue), content: content)
            }
            if seedKeys.contains(key), let seed = control as? NSTextField {
                seed.frame.size.width = 162
                seed.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
                seed.delegate = self
                seed.toolTip = "A whole number from 0 to 18446744073709551615."
                if let draft = seedInput[key] { seed.stringValue = draft }
                let newSeed = NSButton(title: "New Seed", target: self, action: #selector(generateSeed))
                newSeed.frame = NSRect(x: 356, y: y, width: 94, height: 28)
                newSeed.identifier = NSUserInterfaceItemIdentifier("newSeed")
                newSeed.bezelStyle = .rounded
                newSeed.toolTip = "Generate and use a new fixed seed."
                content.addSubview(newSeed)
            }
            y -= 36
        }
        let s = store.value
        func slider(_ value: Double, _ min: Double, _ max: Double) -> NSSlider { NSSlider(value: value, minValue: min, maxValue: max, target: nil, action: nil) }
        func check(_ value: Bool) -> NSButton { let b = NSButton(checkboxWithTitle: "", target: nil, action: nil); b.state = value ? .on : .off; return b }
        if store.kind == .collectionShuffle {
            row("Seconds per saver", "shuffleDuration", slider(s.shuffle.secondsPerSaver, 30, 1800))
            for kind in ShuffleSettings.eligible { row(kind.title, "shuffle-" + kind.rawValue, check(s.shuffle.included.contains(kind.rawValue))) }
            let note = NSTextField(wrappingLabelWithString: "Each selected saver uses its own saved options. Every saver plays once per shuffled cycle. Commonplace stays in the separate AI pack. Select at least one saver.")
            note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
            note.frame = NSRect(x:28,y:102,width:424,height:48); content.addSubview(note)
        } else if store.kind == .worldClockRoom {
            let floor = PickerColorWell(); floor.color = s.floor.color
            let face = PickerColorWell(); face.color = s.face.color
            row("Floor color", "floor", floor); row("Clock color", "face", face)
            row("Camera speed", "speed", slider(s.speed, 0, SaverSettings.maximumSpeed))
            row("Clock density", "density", slider(s.density, 0.7, 1.4))
            row("Smooth seconds", "smooth", check(s.smoothSeconds))
            row("City labels", "labels", check(s.labels))
        } else if store.kind == .voxelCosmos {
            func popup(_ titles: [String], _ index: Int) -> NSPopUpButton {
                let p = NSPopUpButton(); p.addItems(withTitles: titles); p.selectItem(at: index); return p
            }
            let v = s.cosmos
            row("View", "cosmosView", popup(CosmosView.allCases.map(\.title), CosmosView.allCases.firstIndex(of: v.view)!))
            row("Composition", "cosmosComposition", popup(CosmosComposition.allCases.map(\.title), CosmosComposition.allCases.firstIndex(of: v.composition)!))
            row("Camera angle", "cosmosAngle", popup(CosmosAngle.allCases.map(\.title), CosmosAngle.allCases.firstIndex(of: v.angle)!))
            row("Background", "cosmosBackground", popup(CosmosBackground.allCases.map(\.title), CosmosBackground.allCases.firstIndex(of: v.background)!))
            row("Seconds per view", "cosmosDuration", slider(v.secondsPerView, 15, 120))
            row("Motion speed", "cosmosSpeed", slider(v.speed, 0, 3))
            let pixels = NSSlider(value: v.pixelSize, minValue: 2, maxValue: 5, target: nil, action: nil)
            pixels.numberOfTickMarks = 4; pixels.allowsTickMarkValuesOnly = true
            row("Pixel size", "cosmosPixels", pixels)
            row("Soft glow", "cosmosGlow", slider(v.glow, 0, 1))
            row("Star density", "cosmosStars", slider(v.starDensity, 0, 1))
            row("Orbit guides", "cosmosOrbits", check(v.orbits))
            row("Asteroids", "cosmosAsteroids", check(v.asteroids))
            row("Scene captions", "cosmosLabels", check(v.labels))
            let note = NSTextField(wrappingLabelWithString: "A miniature imagined cosmos. Distances and sizes are artistic. Entirely offline. Zero motion holds drift; timed view changes continue.")
            note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
            note.frame = NSRect(x: 28, y: 106, width: 424, height: 38); content.addSubview(note)
        } else if store.kind == .strawberryFieldsForever {
            func popup(_ titles:[String],_ index:Int)->NSPopUpButton {let p=NSPopUpButton();p.addItems(withTitles:titles);p.selectItem(at:index);return p}
            func choice<T:FineChoice>(_ label:String,_ key:String,_ value:T) {
                let values=Array(T.allCases);row(label,key,popup(values.map(\.title),values.firstIndex(of:value)!))
            }
            let v=s.strawberry
            if revealLore || v.loreMode {row("Enable Lore Mode","strawberryLoreMode",check(v.loreMode))}
            if v.loreMode {
                row("Lore density","strawberryLore",popup(StrawberryLore.allCases.map {$0.title},StrawberryLore.allCases.firstIndex(of:v.lore)!))
                row("Environment balance","strawberryBalance",popup(StrawberryBalance.allCases.map {$0.title},StrawberryBalance.allCases.firstIndex(of:v.balance)!))
                row("Hype weather","strawberryWeather",popup(StrawberryWeather.allCases.map {$0.rawValue.capitalized},StrawberryWeather.allCases.firstIndex(of:v.weather)!))
                row("Text fragments","strawberryText",popup(StrawberryText.allCases.map {$0.rawValue.capitalized},StrawberryText.allCases.firstIndex(of:v.text)!))
                row("Network visibility","strawberryNetwork",popup(StrawberryNetwork.allCases.map {$0.rawValue.capitalized},StrawberryNetwork.allCases.firstIndex(of:v.network)!))
            } else {
                choice("Palette","strawberryFinePalette",v.fineArt.palette)
                choice("Composition","strawberryFineComposition",v.fineArt.composition)
                choice("Root / circuit blend","strawberryFineBlend",v.fineArt.blend)
                choice("Motion","strawberryFineMotion",v.fineArt.motion)
                choice("Texture","strawberryFineTexture",v.fineArt.texture)
                choice("Form literalness","strawberryFineLiteralness",v.fineArt.literalness)
                choice("Signal visibility","strawberryFineSignal",v.fineArt.signal)
            }
            row("Scene seed","strawberrySeedBehavior",popup(ArtSeed.allCases.map(\.title),ArtSeed.allCases.firstIndex(of:v.seedBehavior)!))
            row("Fixed seed","strawberrySeed",NSTextField(string:String(v.seed)))
            let note=NSTextField(wrappingLabelWithString:v.loreMode ? "The original interpretation. Entirely offline. Daily compositions use UTC." : "A slowly evolving moving print. Entirely offline. Daily compositions use UTC.")
            note.font = .systemFont(ofSize:11);note.textColor = .secondaryLabelColor
            note.frame=NSRect(x:28,y:117,width:424,height:40);content.addSubview(note)
            updateAvailability(s)
        } else if store.kind == .goodResearchTakesTime {
            func popup(_ titles:[String],_ index:Int)->NSPopUpButton {let p=NSPopUpButton();p.addItems(withTitles:titles);p.selectItem(at:index);return p}
            func choice<T:FineChoice>(_ label:String,_ key:String,_ value:T) {
                let values=Array(T.allCases);row(label,key,popup(values.map(\.title),values.firstIndex(of:value)!))
            }
            let v=s.research
            if revealLore || v.loreMode {row("Enable Lore Mode","researchLoreMode",check(v.loreMode))}
            if v.loreMode {
                row("Lore density","researchLore",popup(ResearchLore.allCases.map {$0.title},ResearchLore.allCases.firstIndex(of:v.lore)!))
                row("Environment","researchEnvironment",popup(ResearchEnvironment.allCases.map {$0.title},ResearchEnvironment.allCases.firstIndex(of:v.environment)!))
                row("Maze presence","researchMazes",popup(ResearchMazePresence.allCases.map {$0.rawValue.capitalized},ResearchMazePresence.allCases.firstIndex(of:v.mazes)!))
                row("Research activity","researchActivity",popup(ResearchActivity.allCases.map {$0.rawValue.capitalized},ResearchActivity.allCases.firstIndex(of:v.activity)!))
                row("Text","researchText",popup(ResearchText.allCases.map {$0.rawValue.capitalized},ResearchText.allCases.firstIndex(of:v.text)!))
            } else {
                choice("Palette","researchFinePalette",v.fineArt.palette)
                choice("Maze style","researchFineDrawing",v.fineArt.drawing)
                choice("Line character","researchFineLine",v.fineArt.line)
                choice("Chair motion","researchFineChair",v.fineArt.chair)
                choice("Pace","researchFinePace",v.fineArt.pace)
                choice("Density","researchFineDensity",v.fineArt.density)
                choice("Composition","researchFineComposition",v.fineArt.composition)
            }
            row("Scene seed","researchSeedBehavior",popup(ArtSeed.allCases.map(\.title),ArtSeed.allCases.firstIndex(of:v.seedBehavior)!))
            row("Fixed seed","researchSeed",NSTextField(string:String(v.seed)))
            let note=NSTextField(wrappingLabelWithString:v.loreMode ? "The original interpretation. Entirely offline. Daily compositions use UTC." : "A slowly evolving moving print. Entirely offline. Daily compositions use UTC.")
            note.font = .systemFont(ofSize:11);note.textColor = .secondaryLabelColor
            note.frame=NSRect(x:28,y:117,width:424,height:40);content.addSubview(note)
            updateAvailability(s)
        } else if store.kind == .flourish {
            func popup(_ titles:[String],_ index:Int)->NSPopUpButton {let p=NSPopUpButton();p.addItems(withTitles:titles);p.selectItem(at:index);return p}
            let v=s.flourish
            row("Palette","flourishPalette",popup(FlourishPalette.allCases.map {$0.title},FlourishPalette.allCases.firstIndex(of:v.palette)!))
            row("Growth style","flourishStyle",popup(FlourishStyle.allCases.map {$0.rawValue.capitalized},FlourishStyle.allCases.firstIndex(of:v.style)!))
            row("Background","flourishBackground",popup(FlourishBackground.allCases.map {$0.rawValue.capitalized},FlourishBackground.allCases.firstIndex(of:v.background)!))
            row("Line character","flourishLine",popup(FlourishLine.allCases.map {$0.title},FlourishLine.allCases.firstIndex(of:v.line)!))
            row("Scene seed","flourishSeedBehavior",popup(ArtSeed.allCases.map {$0.title},ArtSeed.allCases.firstIndex(of:v.seedBehavior)!))
            row("Fixed seed","flourishSeed",NSTextField(string:String(v.seed)))
            row("Growth speed","flourishSpeed",slider(v.speed,0.3,2))
            row("Density","flourishDensity",slider(v.density,0,1))
            row("Flowers","flourishFlowers",slider(v.flowers,0,1))
            row("Leaves","flourishLeaves",slider(v.leaves,0,1))
            row("Watercolor wash","flourishWash",check(v.wash))
            row("Gentle breeze","flourishBreeze",check(v.breeze))
            let note=NSTextField(wrappingLabelWithString:"A botanical drawing grows, rests, and gently gives way to a new composition. Daily seeds use UTC. Entirely offline.")
            note.font = .systemFont(ofSize:11);note.textColor = .secondaryLabelColor
            note.frame=NSRect(x:28,y:117,width:424,height:65);content.addSubview(note)
            updateAvailability(s)
        } else if store.kind == .lattice {
            func popup(_ titles:[String],_ index:Int)->NSPopUpButton {let p=NSPopUpButton();p.addItems(withTitles:titles);p.selectItem(at:index);return p}
            let v=s.lattice
            row("Simulation","latticeMode",popup(LatticeMode.allCases.map {$0.rawValue.capitalized},LatticeMode.allCases.firstIndex(of:v.mode)!))
            row("Palette","latticePalette",popup(LatticePalette.allCases.map {$0.title},LatticePalette.allCases.firstIndex(of:v.palette)!))
            row("Pixel size","latticePixels",popup(LatticePixel.allCases.map {$0.rawValue.capitalized},LatticePixel.allCases.firstIndex(of:v.pixels)!))
            row("Grid treatment","latticeGrid",popup(LatticeGrid.allCases.map {$0.title},LatticeGrid.allCases.firstIndex(of:v.grid)!))
            row("Scene seed","latticeSeedBehavior",popup(ArtSeed.allCases.map {$0.title},ArtSeed.allCases.firstIndex(of:v.seedBehavior)!))
            row("Fixed seed","latticeSeed",NSTextField(string:String(v.seed)))
            row("Activity","latticeActivity",slider(v.activity,0,1))
            row("Generations / sec","latticeSpeed",slider(v.speed,5,18))
            row("Glow","latticeGlow",slider(v.glow,0,1))
            row("Light persistence","latticePersistence",slider(v.persistence,0,1))
            row("Events","latticeEvents",slider(v.events,0,1))
            let note=NSTextField(wrappingLabelWithString:"A luminous cellular ecosystem. Local seeds keep it alive without full-grid resets. Daily seeds use UTC. Entirely offline.")
            note.font = .systemFont(ofSize:11);note.textColor = .secondaryLabelColor
            note.frame=NSRect(x:28,y:117,width:424,height:65);content.addSubview(note)
            updateAvailability(s)
        } else if store.kind == .dapple {
            func popup(_ titles: [String], _ index: Int) -> NSPopUpButton {
                let p = NSPopUpButton(); p.addItems(withTitles: titles); p.selectItem(at: index); return p
            }
            let v = s.dapple
            row("Palette", "dapplePalette", popup(DapplePalette.allCases.map { $0.title }, DapplePalette.allCases.firstIndex(of: v.palette)!))
            row("Material", "dappleMaterial", popup(DappleMaterial.allCases.map { $0.rawValue.capitalized }, DappleMaterial.allCases.firstIndex(of: v.material)!))
            row("Motion", "dappleMotion", popup(DappleMotion.allCases.map { $0.rawValue.capitalized }, DappleMotion.allCases.firstIndex(of: v.motion)!))
            row("Dot count", "dappleDensity", popup(DappleDensity.allCases.map { $0.rawValue.capitalized }, DappleDensity.allCases.firstIndex(of: v.density)!))
            row("Dot size", "dappleSize", popup(DappleSize.allCases.map { $0.rawValue.capitalized }, DappleSize.allCases.firstIndex(of: v.size)!))
            row("Scene seed", "dappleSeedBehavior", popup(DappleSeed.allCases.map { $0.title }, DappleSeed.allCases.firstIndex(of: v.seedBehavior)!))
            let seed = NSTextField(string: String(v.seed))
            row("Fixed seed", "dappleSeed", seed)
            row("Motion speed", "dappleSpeed", slider(v.speed, 0.35, 1.7))
            row("Surface texture", "dappleTexture", slider(v.texture, 0, 1))
            row("Soft shadows", "dappleShadows", check(v.shadows))
            row("Paper background", "dappleBackground", check(v.backgroundTexture))
            row("Occasional events", "dappleEvents", check(v.events))
            let note = NSTextField(wrappingLabelWithString: "Tactile circles, invisible hills, unhurried surprises. Daily scenes use the UTC date; a fixed seed repeats the same starting composition. Entirely offline.")
            note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
            note.frame = NSRect(x: 28, y: 117, width: 424, height: 65); content.addSubview(note)
            updateAvailability(s)
        } else if store.kind == .paperSky {
            func popup(_ titles: [String], _ index: Int) -> NSPopUpButton {
                let p = NSPopUpButton(); p.addItems(withTitles: titles); p.selectItem(at: index); return p
            }
            let v = s.paperSky
            row("Viewpoint", "paperCamera", popup(PaperCamera.allCases.map(\.title), PaperCamera.allCases.firstIndex(of: v.camera)!))
            row("Sunset colors", "paperPalette", popup(PaperPalette.allCases.map(\.title), PaperPalette.allCases.firstIndex(of: v.palette)!))
            row("Seconds per view", "paperDuration", slider(v.secondsPerView, 20, 120))
            row("Flight speed", "paperSpeed", slider(v.speed, 0, 3))
            row("Cloud cover", "paperClouds", slider(v.clouds, 0, 1))
            row("Other airplanes", "paperCompanions", check(v.companions))
            row("Vapor trails", "paperTrails", check(v.trails))
            row("Striped sun", "paperSun", check(v.sun))
            row("Soft glow", "paperGlow", slider(v.glow, 0, 1))
            let note = NSTextField(wrappingLabelWithString: "An endless flight through procedurally shaped skies. A new sky on each launch, with gradual camera changes. Entirely offline. Zero speed holds flight and sunset colors; viewpoint changes continue.")
            note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
            note.frame = NSRect(x: 28, y: 117, width: 424, height: 65); content.addSubview(note)
        } else {
            let style = NSPopUpButton(); style.addItems(withTitles: ["Vector map · Worldwide · Online", "Line map · 3 cities · Offline", "Traditional map · Worldwide · Online"])
            style.selectItem(at: MapStyle.allCases.firstIndex(of: s.mapStyle)!)
            row("Map style", "mapStyle", style)
            let palette = NSPopUpButton(); palette.addItems(withTitles: MapPalette.allCases.map { $0.rawValue.capitalized })
            palette.selectItem(at: MapPalette.allCases.firstIndex(of: s.palette)!)
            row("Color scheme", "palette", palette)
            row("Movement speed", "speed", slider(s.speed, 0, SaverSettings.maximumSpeed))
            row("Street labels", "streetLabels", check(s.streetLabels))
            row("Water", "water", check(s.water))
            row("Parks", "parks", check(s.parks))
            row("Points of interest", "pointsOfInterest", check(s.pointsOfInterest))
            row("Effect intensity", "intensity", slider(s.intensity, 0, 1))
            row("Paper grain", "grain", check(s.grain))
            row("Soft vignette", "vignette", check(s.vignette))
            row("City label", "labels", check(s.labels))
            let note = NSTextField(wrappingLabelWithString: "Online styles use cached maps or bundled fallback when unavailable. * marks bundled Paris, Boston or Tokyo only. Offline line maps always use these cities. Traditional maps have fixed details.")
            note.font = .systemFont(ofSize: 11); note.textColor = .secondaryLabelColor
            note.frame = NSRect(x: 28, y: 102, width: 424, height: 48); content.addSubview(note)
            updateAvailability(s)
        }
        controls["latticePersistence"]?.toolTip = "How long fading cells leave a trail of light."
        controls["strawberryFineLiteralness"]?.toolTip = "How recognizable the forms are, from abstract marks to familiar shapes."
        let seedError = NSTextField(labelWithString: "")
        seedError.frame = NSRect(x: 28, y: 83, width: 424, height: 20)
        seedError.font = .systemFont(ofSize: 11)
        seedError.textColor = .systemRed
        content.addSubview(seedError); controls["seedError"] = seedError
        updateAvailability(s)
        _ = validateSeeds()
        content.addSubview(ConfigurationSupportFooter(kind: store.kind, frame: NSRect(x: 28, y: 55, width: 424, height: 24)))
        let revert = NSButton(title: "Revert Changes", target: self, action: #selector(revertChanges))
        revert.frame = NSRect(x: 194, y: 20, width: 150, height: 32); revert.bezelStyle = .rounded
        revert.toolTip = "Restore the settings from when this options sheet opened."
        revert.identifier = NSUserInterfaceItemIdentifier("revert")
        revertButton = revert
        content.addSubview(revert)
        let reset = NSButton(title: "Restore Defaults", target: self, action: #selector(reset))
        reset.frame = NSRect(x: 24, y: 20, width: 160, height: 32); reset.bezelStyle = .rounded
        let done = NSButton(title: "Done", target: self, action: #selector(done))
        done.frame = NSRect(x: 360, y: 20, width: 90, height: 32); done.bezelStyle = .rounded; done.keyEquivalent = "\r"
        reset.identifier = NSUserInterfaceItemIdentifier("reset")
        done.identifier = NSUserInterfaceItemIdentifier("done")
        content.addSubview(reset); content.addSubview(done)
        refreshDirtyState()
        ConfigurationPanelLayout.apply(to: window, preferredHeight: preferredContentHeight, distanceFromTop: scrollOffset)
    }
    private func addValueLabel(key: String, text: String, content: NSView) {
        guard let control = controls[key] else { return }
        control.frame.size.width = 178
        let label = NSTextField(labelWithString: text); label.alignment = .right
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        label.frame = NSRect(x: 374, y: control.frame.minY + 4, width: 76, height: 22)
        label.identifier = NSUserInterfaceItemIdentifier(key + "Value")
        label.setAccessibilityLabel("\(control.accessibilityLabel() ?? key) value")
        content.addSubview(label); controls[key + "Value"] = label
    }
    @objc private func update() {
        var value = store.value
        if let duration = controls["shuffleDuration"] {
            value.shuffle.secondsPerSaver = duration.doubleValue
            let selected = ShuffleSettings.eligible.filter { (controls["shuffle-" + $0.rawValue] as? NSButton)?.state == .on }
            if !selected.isEmpty { value.shuffle.included = selected.map(\.rawValue) }
            else if let previous = value.shuffle.selected.first { (controls["shuffle-" + previous.rawValue] as? NSButton)?.state = .on }
        }
        let previousModes = [value.strawberry.loreMode, value.research.loreMode]
        if let c = controls["floor"] as? NSColorWell { value.floor = RGB(c.color) }
        if let c = controls["face"] as? NSColorWell { value.face = RGB(c.color) }
        if let c = controls["speed"] { value.speed = c.doubleValue }
        if let c = controls["density"] { value.density = c.doubleValue }
        if let c = controls["intensity"] { value.intensity = c.doubleValue }
        if let c = controls["smooth"] as? NSButton { value.smoothSeconds = c.state == .on }
        if let c = controls["labels"] as? NSButton { value.labels = c.state == .on }
        if let c = controls["grain"] as? NSButton { value.grain = c.state == .on }
        if let c = controls["vignette"] as? NSButton { value.vignette = c.state == .on }
        if let c = controls["mapStyle"] as? NSPopUpButton, MapStyle.allCases.indices.contains(c.indexOfSelectedItem) { value.mapStyle = MapStyle.allCases[c.indexOfSelectedItem] }
        if let c = controls["streetLabels"] as? NSButton { value.streetLabels = c.state == .on }
        if let c = controls["water"] as? NSButton { value.water = c.state == .on }
        if let c = controls["parks"] as? NSButton { value.parks = c.state == .on }
        if let c = controls["pointsOfInterest"] as? NSButton { value.pointsOfInterest = c.state == .on }
        if let c = controls["palette"] as? NSPopUpButton, MapPalette.allCases.indices.contains(c.indexOfSelectedItem) { value.palette = MapPalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["cosmosComposition"] as? NSPopUpButton, CosmosComposition.allCases.indices.contains(c.indexOfSelectedItem) { value.cosmos.composition = CosmosComposition.allCases[c.indexOfSelectedItem] }
        if let c = controls["cosmosView"] as? NSPopUpButton, CosmosView.allCases.indices.contains(c.indexOfSelectedItem) { value.cosmos.view = CosmosView.allCases[c.indexOfSelectedItem] }
        if let c = controls["cosmosAngle"] as? NSPopUpButton, CosmosAngle.allCases.indices.contains(c.indexOfSelectedItem) { value.cosmos.angle = CosmosAngle.allCases[c.indexOfSelectedItem] }
        if let c = controls["cosmosBackground"] as? NSPopUpButton, CosmosBackground.allCases.indices.contains(c.indexOfSelectedItem) { value.cosmos.background = CosmosBackground.allCases[c.indexOfSelectedItem] }
        if let c = controls["cosmosDuration"] { value.cosmos.secondsPerView = c.doubleValue }
        if let c = controls["cosmosSpeed"] { value.cosmos.speed = c.doubleValue }
        if let c = controls["cosmosPixels"] { value.cosmos.pixelSize = c.doubleValue }
        if let c = controls["cosmosGlow"] { value.cosmos.glow = c.doubleValue }
        if let c = controls["cosmosStars"] { value.cosmos.starDensity = c.doubleValue }
        if let c = controls["cosmosOrbits"] as? NSButton { value.cosmos.orbits = c.state == .on }
        if let c = controls["cosmosAsteroids"] as? NSButton { value.cosmos.asteroids = c.state == .on }
        if let c = controls["cosmosLabels"] as? NSButton { value.cosmos.labels = c.state == .on }
        if let c = controls["paperCamera"] as? NSPopUpButton, PaperCamera.allCases.indices.contains(c.indexOfSelectedItem) { value.paperSky.camera = PaperCamera.allCases[c.indexOfSelectedItem] }
        if let c = controls["paperPalette"] as? NSPopUpButton, PaperPalette.allCases.indices.contains(c.indexOfSelectedItem) { value.paperSky.palette = PaperPalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["paperDuration"] { value.paperSky.secondsPerView = c.doubleValue }
        if let c = controls["paperSpeed"] { value.paperSky.speed = c.doubleValue }
        if let c = controls["paperClouds"] { value.paperSky.clouds = c.doubleValue }
        if let c = controls["paperGlow"] { value.paperSky.glow = c.doubleValue }
        if let c = controls["paperCompanions"] as? NSButton { value.paperSky.companions = c.state == .on }
        if let c = controls["paperTrails"] as? NSButton { value.paperSky.trails = c.state == .on }
        if let c = controls["paperSun"] as? NSButton { value.paperSky.sun = c.state == .on }
        if let c = controls["dapplePalette"] as? NSPopUpButton, DapplePalette.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.palette = DapplePalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleMaterial"] as? NSPopUpButton, DappleMaterial.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.material = DappleMaterial.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleMotion"] as? NSPopUpButton, DappleMotion.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.motion = DappleMotion.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleDensity"] as? NSPopUpButton, DappleDensity.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.density = DappleDensity.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleSize"] as? NSPopUpButton, DappleSize.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.size = DappleSize.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleSeedBehavior"] as? NSPopUpButton, DappleSeed.allCases.indices.contains(c.indexOfSelectedItem) { value.dapple.seedBehavior = DappleSeed.allCases[c.indexOfSelectedItem] }
        if let c = controls["dappleSpeed"] { value.dapple.speed = c.doubleValue }
        if let c = controls["dappleTexture"] { value.dapple.texture = c.doubleValue }
        if let c = controls["dappleShadows"] as? NSButton { value.dapple.shadows = c.state == .on }
        if let c = controls["dappleBackground"] as? NSButton { value.dapple.backgroundTexture = c.state == .on }
        if let c = controls["dappleEvents"] as? NSButton { value.dapple.events = c.state == .on }
        if let seed = seedValue("dappleSeed") { value.dapple.seed = seed }
        if let c = controls["strawberryLore"] as? NSPopUpButton, StrawberryLore.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.lore = StrawberryLore.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryBalance"] as? NSPopUpButton, StrawberryBalance.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.balance = StrawberryBalance.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryPace"] as? NSPopUpButton, StrawberryPace.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.pace = StrawberryPace.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryWeather"] as? NSPopUpButton, StrawberryWeather.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.weather = StrawberryWeather.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryNetwork"] as? NSPopUpButton, StrawberryNetwork.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.network = StrawberryNetwork.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryPalette"] as? NSPopUpButton, StrawberryPalette.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.palette = StrawberryPalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryWind"] as? NSPopUpButton, StrawberryWind.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.wind = StrawberryWind.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryDensity"] as? NSPopUpButton, StrawberryDensity.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.density = StrawberryDensity.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryText"] as? NSPopUpButton, StrawberryText.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.text = StrawberryText.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberrySeedBehavior"] as? NSPopUpButton, ArtSeed.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.seedBehavior = ArtSeed.allCases[c.indexOfSelectedItem] }
        if let seed = seedValue("strawberrySeed") { value.strawberry.seed = seed }
        if let c = controls["researchLore"] as? NSPopUpButton, ResearchLore.allCases.indices.contains(c.indexOfSelectedItem) { value.research.lore = ResearchLore.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchPace"] as? NSPopUpButton, ResearchPace.allCases.indices.contains(c.indexOfSelectedItem) { value.research.pace = ResearchPace.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchEnvironment"] as? NSPopUpButton, ResearchEnvironment.allCases.indices.contains(c.indexOfSelectedItem) { value.research.environment = ResearchEnvironment.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchPalette"] as? NSPopUpButton, ResearchPalette.allCases.indices.contains(c.indexOfSelectedItem) { value.research.palette = ResearchPalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchActivity"] as? NSPopUpButton, ResearchActivity.allCases.indices.contains(c.indexOfSelectedItem) { value.research.activity = ResearchActivity.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchMazes"] as? NSPopUpButton, ResearchMazePresence.allCases.indices.contains(c.indexOfSelectedItem) { value.research.mazes = ResearchMazePresence.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchText"] as? NSPopUpButton, ResearchText.allCases.indices.contains(c.indexOfSelectedItem) { value.research.text = ResearchText.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchSeedBehavior"] as? NSPopUpButton, ArtSeed.allCases.indices.contains(c.indexOfSelectedItem) { value.research.seedBehavior = ArtSeed.allCases[c.indexOfSelectedItem] }
        if let seed = seedValue("researchSeed") { value.research.seed = seed }
        if let c = controls["flourishPalette"] as? NSPopUpButton, FlourishPalette.allCases.indices.contains(c.indexOfSelectedItem) { value.flourish.palette = FlourishPalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["flourishStyle"] as? NSPopUpButton, FlourishStyle.allCases.indices.contains(c.indexOfSelectedItem) { value.flourish.style = FlourishStyle.allCases[c.indexOfSelectedItem] }
        if let c = controls["flourishBackground"] as? NSPopUpButton, FlourishBackground.allCases.indices.contains(c.indexOfSelectedItem) { value.flourish.background = FlourishBackground.allCases[c.indexOfSelectedItem] }
        if let c = controls["flourishLine"] as? NSPopUpButton, FlourishLine.allCases.indices.contains(c.indexOfSelectedItem) { value.flourish.line = FlourishLine.allCases[c.indexOfSelectedItem] }
        if let c = controls["flourishSeedBehavior"] as? NSPopUpButton, ArtSeed.allCases.indices.contains(c.indexOfSelectedItem) { value.flourish.seedBehavior = ArtSeed.allCases[c.indexOfSelectedItem] }
        if let c=controls["flourishSpeed"] {value.flourish.speed=c.doubleValue}
        if let c=controls["flourishDensity"] {value.flourish.density=c.doubleValue}
        if let c=controls["flourishFlowers"] {value.flourish.flowers=c.doubleValue}
        if let c=controls["flourishLeaves"] {value.flourish.leaves=c.doubleValue}
        if let c=controls["flourishWash"] as? NSButton {value.flourish.wash=c.state == .on}
        if let c=controls["flourishBreeze"] as? NSButton {value.flourish.breeze=c.state == .on}
        if let seed = seedValue("flourishSeed") { value.flourish.seed = seed }
        if let c = controls["latticeMode"] as? NSPopUpButton, LatticeMode.allCases.indices.contains(c.indexOfSelectedItem) { value.lattice.mode = LatticeMode.allCases[c.indexOfSelectedItem] }
        if let c = controls["latticePalette"] as? NSPopUpButton, LatticePalette.allCases.indices.contains(c.indexOfSelectedItem) { value.lattice.palette = LatticePalette.allCases[c.indexOfSelectedItem] }
        if let c = controls["latticePixels"] as? NSPopUpButton, LatticePixel.allCases.indices.contains(c.indexOfSelectedItem) { value.lattice.pixels = LatticePixel.allCases[c.indexOfSelectedItem] }
        if let c = controls["latticeGrid"] as? NSPopUpButton, LatticeGrid.allCases.indices.contains(c.indexOfSelectedItem) { value.lattice.grid = LatticeGrid.allCases[c.indexOfSelectedItem] }
        if let c = controls["latticeSeedBehavior"] as? NSPopUpButton, ArtSeed.allCases.indices.contains(c.indexOfSelectedItem) { value.lattice.seedBehavior = ArtSeed.allCases[c.indexOfSelectedItem] }
        if let c=controls["latticeActivity"] {value.lattice.activity=c.doubleValue}
        if let c=controls["latticeSpeed"] {value.lattice.speed=c.doubleValue}
        if let c=controls["latticeGlow"] {value.lattice.glow=c.doubleValue}
        if let c=controls["latticePersistence"] {value.lattice.persistence=c.doubleValue}
        if let c=controls["latticeEvents"] {value.lattice.events=c.doubleValue}
        if let seed = seedValue("latticeSeed") { value.lattice.seed = seed }
        if let c=controls["strawberryLoreMode"] as? NSButton {value.strawberry.loreMode = c.state == .on}
        if let c = controls["strawberryFinePalette"] as? NSPopUpButton, StrawberryGround.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.palette = StrawberryGround.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineComposition"] as? NSPopUpButton, StrawberryComposition.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.composition = StrawberryComposition.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineBlend"] as? NSPopUpButton, RootBlend.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.blend = RootBlend.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineMotion"] as? NSPopUpButton, PrintMotion.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.motion = PrintMotion.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineTexture"] as? NSPopUpButton, PrintTexture.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.texture = PrintTexture.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineLiteralness"] as? NSPopUpButton, FormLiteralness.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.literalness = FormLiteralness.allCases[c.indexOfSelectedItem] }
        if let c = controls["strawberryFineSignal"] as? NSPopUpButton, PrintSignal.allCases.indices.contains(c.indexOfSelectedItem) { value.strawberry.fineArt.signal = PrintSignal.allCases[c.indexOfSelectedItem] }
        if let c=controls["researchLoreMode"] as? NSButton {value.research.loreMode = c.state == .on}
        if let c = controls["researchFinePalette"] as? NSPopUpButton, ResearchGround.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.palette = ResearchGround.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFineDrawing"] as? NSPopUpButton, ResearchDrawing.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.drawing = ResearchDrawing.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFineLine"] as? NSPopUpButton, PrintLine.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.line = PrintLine.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFineChair"] as? NSPopUpButton, ChairMotion.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.chair = ChairMotion.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFinePace"] as? NSPopUpButton, PrintPace.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.pace = PrintPace.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFineDensity"] as? NSPopUpButton, PrintDensity.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.density = PrintDensity.allCases[c.indexOfSelectedItem] }
        if let c = controls["researchFineComposition"] as? NSPopUpButton, ResearchComposition.allCases.indices.contains(c.indexOfSelectedItem) { value.research.fineArt.composition = ResearchComposition.allCases[c.indexOfSelectedItem] }
        store.value = value; changed(store.value); updateAvailability(value)
        for (key, control) in controls where control is NSSlider {
            controls[key + "Value"]?.stringValue = sliderValue(key, control.doubleValue)
        }
        _ = validateSeeds()
        refreshDirtyState()
        if previousModes != [value.strawberry.loreMode,value.research.loreMode] {revealLore=true;build()}
    }
    private func updateAvailability(_ value: SaverSettings) {
        controls["strawberrySeed"]?.isEnabled = value.strawberry.seedBehavior == .fixed
        controls["researchSeed"]?.isEnabled = value.research.seedBehavior == .fixed
        controls["strawberryText"]?.isEnabled = value.strawberry.lore != .pureArt
        controls["researchText"]?.isEnabled = value.research.lore != .pureArt
        controls["flourishSeed"]?.isEnabled = value.flourish.seedBehavior == .fixed
        controls["latticeSeed"]?.isEnabled = value.lattice.seedBehavior == .fixed
        controls["dappleSeed"]?.isEnabled = value.dapple.seedBehavior == .fixed
        for key in ["streetLabels", "water", "parks", "pointsOfInterest"] {
            controls[key]?.isEnabled = value.mapStyle != .traditional
            controls[key]?.toolTip = value.mapStyle == .traditional ? "Traditional maps include fixed labels and details. Choose a vector map to customize them." : "Show this detail on vector maps."
        }
        for key in ["grain", "intensity"] {
            controls[key]?.isEnabled = value.mapStyle == .traditional
            controls[key]?.toolTip = "Available with Traditional map style."
            controls[key + "Value"]?.isEnabled = value.mapStyle == .traditional
        }
    }
    private func sliderValue(_ key: String, _ value: Double) -> String {
        switch key {
        case "cosmosDuration", "paperDuration": return String(format: "%.0f s", value)
        case "cosmosPixels": return String(format: "%.0f px", value)
        case "latticeSpeed": return String(format: "%.1f /s", value)
        case "speed", "density", "cosmosSpeed", "paperSpeed", "dappleSpeed", "flourishSpeed":
            return String(format: "%.2f×", value)
        case "shuffleDuration": return String(format: "%.0f s", value)
        default: return String(format: "%.0f%%", value * 100)
        }
    }
    private func seedValue(_ key: String) -> UInt64? {
        guard let field = controls[key] else { return nil }
        return ConfigurationSeed.parse(field.stringValue)
    }
    @discardableResult private func validateSeeds() -> Bool {
        var valid = true
        for key in seedKeys {
            guard let field = controls[key] as? NSTextField else { continue }
            let invalid = field.isEnabled && seedValue(key) == nil
            field.textColor = invalid ? .systemRed : .labelColor
            field.setAccessibilityHelp(invalid ? ConfigurationSeed.invalidMessage : field.toolTip)
            valid = valid && !invalid
        }
        controls["seedError"]?.stringValue = valid ? "" : "Invalid seed: enter a whole number from 0 to 18446744073709551615."
        return valid
    }
    func controlTextDidChange(_ notification: Notification) { _ = validateSeeds() }
    @objc private func generateSeed() {
        guard let key = seedKeys.first(where: { controls[$0] != nil }),
              let mode = controls[key + "Behavior"] as? NSPopUpButton else { return }
        // End editing before replacing text so the field editor cannot restore its draft.
        window?.makeFirstResponder(nil)
        let previous = seedValue(key)
        let settings = store.value
        let stored: UInt64
        switch key {
        case "dappleSeed": stored = settings.dapple.seed
        case "flourishSeed": stored = settings.flourish.seed
        case "latticeSeed": stored = settings.lattice.seed
        case "strawberrySeed": stored = settings.strawberry.seed
        default: stored = settings.research.seed
        }
        var seed = UInt64.random(in: UInt64.min...UInt64.max)
        while seed == stored || seed == previous { seed = UInt64.random(in: UInt64.min...UInt64.max) }
        controls[key]?.stringValue = String(seed)
        let fixedIndex = key == "dappleSeed" ? DappleSeed.allCases.firstIndex(of: .fixed)! : ArtSeed.allCases.firstIndex(of: .fixed)!
        mode.selectItem(at: fixedIndex)
        update()
    }
    private func refreshDirtyState() {
        session.current = store.value
        revertButton?.isEnabled = session.isDirty
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        cancelOperation(control)
        return true
    }
    override func cancelOperation(_ sender: Any?) {
        // End editing first: a field editor can publish its draft while resigning.
        window?.makeFirstResponder(nil)
        session.revert(); store.value = session.current; changed(store.value)
        dismiss(returnCode: .cancel)
    }
    @objc private func revertChanges() {
        window?.makeFirstResponder(nil)
        session.revert(); store.value = session.current; changed(store.value); build(preservingSeedInput: false)
    }
    @objc private func reset() {
        window?.makeFirstResponder(nil)
        session.reset(); store.reset(); changed(store.value); build(preservingSeedInput: false)
    }
    @objc func done() {
        window?.makeFirstResponder(nil)
        update()
        guard validateSeeds() else {
            if let key = seedKeys.first(where: { controls[$0]?.isEnabled == true && seedValue($0) == nil }) {
                if let field = controls[key] {
                    field.scrollToVisible(field.bounds)
                    window?.makeFirstResponder(field)
                }
            }
            return
        }
        session.current = store.value; session.commit()
        dismiss(returnCode: .OK)
    }
    func dismiss(returnCode: NSApplication.ModalResponse) {
        let activeWells = controls.values.compactMap { $0 as? NSColorWell }.filter(\.isActive)
        for well in activeWells { well.deactivate() }
        if !activeWells.isEmpty { NSColorPanel.shared.close() }
        guard let window else { return }
        if let parent = window.sheetParent { parent.endSheet(window, returnCode: returnCode) }
        if NSApp.modalWindow === window { NSApp.stopModal(withCode: returnCode) }
        window.orderOut(nil)
    }
}
