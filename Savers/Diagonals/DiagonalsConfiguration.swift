import AppKit
import UniformTypeIdentifiers

final class DiagonalPreview: NSView {
    let scene=DiagonalsScene()
    private var timer: Timer?
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer=true;layer?.masksToBounds=true;layer?.cornerRadius=10}
    required init?(coder:NSCoder) {nil}
    func play(_ settings:SaverSettings) {
        scene.apply(settings);scene.start()
        if timer == nil {let timer=Timer(timeInterval:1/30.0,repeats:true) {[weak self] _ in self?.render()};self.timer=timer;RunLoop.main.add(timer,forMode:.common)}
        render()
    }
    func stop() {timer?.invalidate();timer=nil;scene.stop()}
    private func render() {guard let layer else {return};layer.contentsScale=window?.backingScaleFactor ?? 1;CATransaction.begin();CATransaction.setDisableActions(true);_ = scene.updateLayer(layer,size:bounds.size,time:ProcessInfo.processInfo.systemUptime,date:Date());CATransaction.commit()}
    override func viewDidChangeBackingProperties() {super.viewDidChangeBackingProperties();render()}
    deinit {timer?.invalidate();scene.stop()}
}

final class DiagonalsConfiguration: NSWindowController,SaverConfiguration {
    private let store:SettingsStore
    private let changed:(SaverSettings)->Void
    private var session:OptionsSession
    private var controls:[String:NSControl]=[:]
    private let preview=DiagonalPreview(frame:NSRect(x:24,y:422,width:512,height:216))
    private var section=0
    private var layoutObserver:ConfigurationLayoutObserver?
    private let preferredHeight:CGFloat=720
    private static let presetsStorageName = "diagonals.presets.v1"
    private var presets:[DiagonalPreset] {
        get {
            guard let data=store.defaults.data(forKey:Self.presetsStorageName),data.count<=1_048_576,
                  let values=try? JSONDecoder().decode([DiagonalPreset].self,from:data) else {return []}
            return Array(values.filter {!$0.name.isEmpty && $0.name.count<=80 && $0.settings == $0.settings.sanitized()}.prefix(64))
        }
        set {if newValue.count<=64,let data=try? JSONEncoder().encode(newValue),data.count<=1_048_576 {store.defaults.set(data,forKey:Self.presetsStorageName)}}
    }
    init(store:SettingsStore,changed:@escaping(SaverSettings)->Void) {
        self.store=store;self.changed=changed;session=OptionsSession(store.value)
        super.init(window:ConfigurationWindow(contentRect:NSRect(x:0,y:0,width:560,height:720),styleMask:[.titled],backing:.buffered,defer:false))
        window?.title="Diagonals";window?.isReleasedWhenClosed=false
        (window as? ConfigurationWindow)?.revertAndClose = {[weak self] in self?.cancelOperation(nil)}
        build()
        if let window {layoutObserver=ConfigurationLayoutObserver(window:window,preferredHeight:preferredHeight)}
    }
    required init?(coder:NSCoder) {nil}
    func prepareForPresentation() {guard let window,!window.isVisible,window.sheetParent == nil else {return};session=OptionsSession(store.value);build();preview.play(store.value)}
    private func publish(_ settings:SaverSettings) {store.value=settings;session.current=store.value;changed(store.value);preview.play(store.value);controls["revert"]?.isEnabled=session.isDirty}
    private func build() {
        guard let window,let content=window.contentView else {return}
        content.subviews.forEach {$0.removeFromSuperview()};controls=[:]
        let title=NSTextField(labelWithString:"Diagonals");title.font = .systemFont(ofSize:22,weight:.semibold);title.frame=NSRect(x:24,y:674,width:300,height:30);content.addSubview(title)
        let subtitle=NSTextField(labelWithString:"Living color, woven light.");subtitle.textColor = .secondaryLabelColor;subtitle.frame=NSRect(x:24,y:648,width:400,height:20);content.addSubview(subtitle)
        preview.frame=NSRect(x:24,y:422,width:512,height:216);content.addSubview(preview)
        let tabs=NSSegmentedControl(labels:["Presets","Colors","Geometry","Surface","Motifs","Motion"],trackingMode:.selectOne,target:self,action:#selector(selectSection(_:)))
        tabs.selectedSegment=section;tabs.frame=NSRect(x:24,y:380,width:512,height:30);tabs.identifier=NSUserInterfaceItemIdentifier("sections");content.addSubview(tabs)
        var y:CGFloat=337
        func row(_ label:String,_ key:String,_ control:NSControl) {
            let field=NSTextField(labelWithString:label);field.frame=NSRect(x:26,y:y+3,width:154,height:24);content.addSubview(field)
            control.frame=NSRect(x:188,y:y,width:344,height:28);control.identifier=NSUserInterfaceItemIdentifier(key);control.setAccessibilityLabel(label);control.target=self;control.action=#selector(update(_:));controls[key]=control;content.addSubview(control);y-=38
        }
        func popup<T:CaseIterable & RawRepresentable & Equatable>(_ value:T) -> NSPopUpButton where T.RawValue == String {
            let p=NSPopUpButton();p.addItems(withTitles:Array(T.allCases).map {diagonalTitle($0.rawValue)});p.selectItem(at:Array(T.allCases).firstIndex(of:value)!);return p
        }
        func slider(_ index:Int) {let item=DiagonalsSettings.ranges[index];let s=NSSlider(value:store.value.diagonals[keyPath:item.1],minValue:item.2.lowerBound,maxValue:item.2.upperBound,target:nil,action:nil);s.isContinuous=true;row(item.0,"slider\(index)",s)
            s.frame.size.width=270
            let label=NSTextField(labelWithString:readout(index,s.doubleValue));label.alignment = .right;label.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
            label.frame=NSRect(x:466,y:s.frame.minY+3,width:64,height:24);label.identifier=NSUserInterfaceItemIdentifier("slider\(index)Value");controls["slider\(index)Value"]=label;content.addSubview(label)
        }
        func button(_ title:String,_ action:Selector,_ x:CGFloat,_ yy:CGFloat,_ width:CGFloat=150,_ id:String?=nil) {
            let b=NSButton(title:title,target:self,action:action);b.bezelStyle = .rounded;b.frame=NSRect(x:x,y:yy,width:width,height:30);b.identifier=NSUserInterfaceItemIdentifier(id ?? title);controls[id ?? title]=b;content.addSubview(b)
        }
        let s=store.value.diagonals
        switch section {
        case 0:
            let p=NSPopUpButton();p.addItem(withTitle:"Choose a composition…");p.addItems(withTitles:DiagonalPreset.builtins.map(\.name));p.menu?.addItem(.separator());p.addItems(withTitles:presets.map {"Saved · " + $0.name});row("Composition","preset",p)
            if let i=DiagonalPreset.builtins.firstIndex(where:{$0.settings == s}) {p.selectItem(at:i+1)}
            else if let i=presets.firstIndex(where:{$0.settings == s}) {p.selectItem(at:DiagonalPreset.builtins.count+2+i)}
            button("Save As…",#selector(savePreset),24,285);button("Rename Saved…",#selector(renamePreset),190,285);button("Delete Saved…",#selector(deletePreset),356,285)
            controls["Rename Saved…"]?.isEnabled=selectedSaved != nil;controls["Delete Saved…"]?.isEnabled=selectedSaved != nil
            button("Import…",#selector(importPreset),24,245);button("Export…",#selector(exportPreset),190,245);button("Surprise Me",#selector(randomize),356,245)
            let note=NSTextField(wrappingLabelWithString:"Start with a curated composition, then make it yours. Saved presets stay on this Mac. Export a small appearance file to share it.");note.frame=NSRect(x:26,y:140,width:500,height:70);note.textColor = .secondaryLabelColor;content.addSubview(note)
        case 1:
            row("Palette","palette",popup(s.palette));slider(10);slider(11);slider(12)
            let well=PickerColorWell();well.color=s.background.color;row("Background","background",well)
            for index in 0..<6 {let well=PickerColorWell(frame:NSRect(x:188+CGFloat(index)*55,y:134,width:46,height:28));well.color=s.customColors[index%s.customColors.count].color;well.identifier=NSUserInterfaceItemIdentifier("color\(index)");well.setAccessibilityLabel("Custom band color \(index+1)");well.target=self;well.action=#selector(update(_:));controls["color\(index)"]=well;content.addSubview(well)}
            let label=NSTextField(labelWithString:"Custom bands");label.frame=NSRect(x:26,y:136,width:150,height:24);content.addSubview(label)
        case 2:
            row("Geometry","geometry",popup(s.geometry));for i in 0...5 {slider(i)}
        case 3:
            row("Material","material",popup(s.material));for i in 6...9 {slider(i)}
        case 4:
            row("Motif","pattern",popup(s.pattern));for i in 13...15 {slider(i);controls["slider\(i)"]?.isEnabled=s.pattern != .none}
        default:
            row("Motion","motion",popup(s.motion));slider(16)
            let reverse=NSButton(checkboxWithTitle:"Reverse direction",target:nil,action:nil);reverse.state=s.reverse ? .on:.off;row("Direction","reverse",reverse)
            let reduced=NSButton(checkboxWithTitle:"Gentle motion",target:nil,action:nil);reduced.state=s.reducedMotion ? .on:.off;row("Reduced motion","reducedMotion",reduced)
            controls["slider16"]?.isEnabled=s.motion != .still
        }
        content.addSubview(ConfigurationSupportFooter(kind:.diagonals,frame:NSRect(x:24,y:56,width:512,height:24)))
        button("Restore Defaults",#selector(reset),24,16,155,"reset");button("Revert Changes",#selector(revert),196,16,155,"revert");button("Done",#selector(done),440,16,96,"done")
        (controls["done"] as? NSButton)?.keyEquivalent="\r";controls["revert"]?.isEnabled=session.isDirty
        ConfigurationPanelLayout.apply(to:window,preferredHeight:preferredHeight)
    }
    private func readout(_ index:Int,_ value:Double) -> String {
        if index == 0 {return String(format:"%.0f°",value)}
        if index == 1 {return String(format:"%.0f",value)}
        if [5,14,16].contains(index) {return String(format:"%.2f×",value)}
        return String(format:"%.0f%%",value*100)
    }
    @objc private func selectSection(_ sender:NSSegmentedControl) {section=sender.selectedSegment;build()}
    @objc private func update(_ sender:NSControl) {
        guard let key=sender.identifier?.rawValue else {return};var value=store.value
        func selected<T:CaseIterable>(_ type:T.Type) -> T {Array(T.allCases)[(sender as! NSPopUpButton).indexOfSelectedItem]}
        switch key {
        case "geometry":value.diagonals.geometry=selected(DiagonalGeometry.self)
        case "material":value.diagonals.material=selected(DiagonalMaterial.self)
        case "palette":value.diagonals.palette=selected(DiagonalPalette.self)
        case "motion":value.diagonals.motion=selected(DiagonalMotion.self)
        case "pattern":value.diagonals.pattern=selected(DiagonalPattern.self)
        case "reverse":value.diagonals.reverse=(sender as! NSButton).state == .on
        case "reducedMotion":value.diagonals.reducedMotion=(sender as! NSButton).state == .on
        case "background":value.diagonals.background=RGB((sender as! NSColorWell).color)
        case "preset":
            let index=(sender as! NSPopUpButton).indexOfSelectedItem
            if index>0 && index<=DiagonalPreset.builtins.count {value.diagonals=DiagonalPreset.builtins[index-1].settings}
            else {let saved=index-DiagonalPreset.builtins.count-2;if presets.indices.contains(saved) {value.diagonals=presets[saved].settings}}
        default:
            if key.hasPrefix("slider"),let i=Int(key.dropFirst(6)),DiagonalsSettings.ranges.indices.contains(i) {value.diagonals[keyPath:DiagonalsSettings.ranges[i].1]=i == 1 ? sender.doubleValue.rounded():sender.doubleValue;sender.doubleValue=value.diagonals[keyPath:DiagonalsSettings.ranges[i].1];controls[key+"Value"]?.stringValue=readout(i,sender.doubleValue)}
            if key.hasPrefix("color"),let i=Int(key.dropFirst(5)) {while value.diagonals.customColors.count<6 {value.diagonals.customColors.append(value.diagonals.customColors[0])};value.diagonals.customColors[i]=RGB((sender as! NSColorWell).color);value.diagonals.palette = .custom}
        }
        publish(value)
        if key.hasPrefix("color") {(controls["palette"] as? NSPopUpButton)?.selectItem(at:DiagonalPalette.allCases.firstIndex(of:.custom)!)}
        if key == "preset" {controls["Rename Saved…"]?.isEnabled=selectedSaved != nil;controls["Delete Saved…"]?.isEnabled=selectedSaved != nil}
        if ["motion","pattern"].contains(key) {build()}
    }
    @objc private func reset() {session.reset();publish(session.current);build()}
    @objc private func revert() {session.revert();publish(session.current);build()}
    @objc private func done() {session.commit();dismiss(returnCode:.OK)}
    override func cancelOperation(_ sender:Any?) {session.revert();publish(session.current);dismiss(returnCode:.cancel)}
    func dismiss(returnCode:NSApplication.ModalResponse) {
        preview.stop()
        for well in controls.values.compactMap({$0 as? NSColorWell}) where well.isActive {well.deactivate();NSColorPanel.shared.close()}
        guard let window else {return};if let parent=window.sheetParent {parent.endSheet(window,returnCode:returnCode)};if NSApp.modalWindow === window {NSApp.stopModal(withCode:returnCode)};window.orderOut(nil)
    }
    private func error(_ error:Error) {guard let window else {return};let alert=NSAlert(error:error);alert.beginSheetModal(for:window)}
    private func namePrompt(_ title:String,initial:String,completion:@escaping(String)->Void) {
        guard let window else {return};let alert=NSAlert();alert.messageText=title;alert.addButton(withTitle:"Save");alert.addButton(withTitle:"Cancel")
        let field=NSTextField(string:initial);field.frame=NSRect(x:0,y:0,width:300,height:24);alert.accessoryView=field
        alert.beginSheetModal(for:window) {response in
            let name=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            if response == .alertFirstButtonReturn,!name.isEmpty,name.count<=80 {completion(name)}
        }
    }
    @objc private func savePreset() {
        guard presets.count<64 else {error(CocoaError(.fileWriteOutOfSpace));return}
        namePrompt("Save composition",initial:"My Diagonals") {[weak self] name in guard let self else {return};self.presets.append(.init(name:name,settings:self.store.value.diagonals));self.build()}
    }
    private var selectedSaved:Int? {guard let p=controls["preset"] as? NSPopUpButton else {return nil};let i=p.indexOfSelectedItem-DiagonalPreset.builtins.count-2;return presets.indices.contains(i) ? i:nil}
    @objc private func renamePreset() {guard let i=selectedSaved else {return};let old=presets[i];namePrompt("Rename saved composition",initial:old.name) {[weak self] name in guard let self,self.presets.indices.contains(i) else {return};self.presets[i] = .init(name:name,settings:old.settings);self.build()}}
    @objc private func deletePreset() {
        guard let i=selectedSaved,let window else {return};let alert=NSAlert();alert.messageText="Delete “\(presets[i].name)”?";alert.informativeText="Your current composition stays on screen.";alert.addButton(withTitle:"Delete");alert.addButton(withTitle:"Cancel")
        alert.beginSheetModal(for:window) {[weak self] result in guard let self,result == .alertFirstButtonReturn,self.presets.indices.contains(i) else {return};self.presets.remove(at:i);self.build()}
    }
    @objc private func randomize() {var value=store.value;value.diagonals=DiagonalPreset.builtins.randomElement()!.settings;value.diagonals.angle=Double.random(in:24...58);value.diagonals.seed=UInt64.random(in:0...9999);publish(value)}
    @objc private func importPreset() {
        guard let window else {return};let panel=NSOpenPanel();panel.allowedContentTypes=[.json];panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
        panel.beginSheetModal(for:window) {[weak self] response in
            guard let self,response == .OK,let url=panel.url else {return}
            do {let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max;guard size<=DiagonalPresetFile.maximumBytes else {throw CocoaError(.fileReadTooLarge)};let file=try DiagonalPresetFile.decode(Data(contentsOf:url));var value=self.store.value;value.diagonals=file.preset.settings;self.publish(value)} catch {self.error(error)}
        }
    }
    @objc private func exportPreset() {
        guard let window else {return};let panel=NSSavePanel();panel.allowedContentTypes=[.json];panel.nameFieldStringValue="Diagonals.json"
        let preset=DiagonalPreset(name:"My Diagonals",settings:store.value.diagonals)
        panel.beginSheetModal(for:window) {[weak self] response in guard response == .OK,let url=panel.url else {return};do {let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys];try encoder.encode(DiagonalPresetFile(preset:preset)).write(to:url,options:.atomic)} catch {self?.error(error)}}
    }
}
