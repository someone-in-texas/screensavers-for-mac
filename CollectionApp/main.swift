import AppKit
import ScreenSaver

final class CollectionPreviewView:SceneSaverView {
    private(set) var receivedFrame = false
    override func renderPreviewFrame() {
        receivedFrame = true
        super.renderPreviewFrame()
    }
}

final class CollectionDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate,NSTableViewDataSource,NSTableViewDelegate {
    private var window:NSWindow!
    private let table=NSTableView()
    private let stage=NSView()
    private let title=NSTextField(labelWithString:"")
    private let subtitle=NSTextField(wrappingLabelWithString:"")
    private let network=NSButton(checkboxWithTitle:"Allow online maps",target:nil,action:nil)
    private let wallpaperButton=NSButton(title:"Wallpaper…",target:nil,action:nil)
    private var wallpaper: WallpaperController?
    private var wallpaperPanel: NSWindow?
    private let pairingToggle=NSButton(checkboxWithTitle:"Pair Diagonals with wallpaper while this app runs",target:nil,action:nil)
    private let slowdownToggle=NSButton(checkboxWithTitle:"Slow to a stop (experimental)",target:nil,action:nil)
    private let wallpaperStatus=NSTextField(wrappingLabelWithString:"Off by default. Preview does not change your wallpaper.")
    private var restoreWallpaperButton: NSButton?
    private var preview:CollectionPreviewView?
    private let kinds=SaverKind.allCases.filter {$0 != .commonplace}
    private let smoke=CommandLine.arguments.contains("--smoke")
    private let suite="screensavers.collection-smoke.\(UUID().uuidString)"
    func applicationDidFinishLaunching(_ notification:Notification) {
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1160,height:760),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="Screensavers for Mac";window.minSize=NSSize(width:840,height:560);window.delegate=self;window.center()
        guard let content=window.contentView else {return}
        let sidebar=NSScrollView();sidebar.translatesAutoresizingMaskIntoConstraints=false;sidebar.hasVerticalScroller=true;sidebar.borderType = .noBorder
        let column=NSTableColumn(identifier:NSUserInterfaceItemIdentifier("saver"));column.title="Collection";table.addTableColumn(column);table.headerView=nil;table.rowHeight=42;table.style = .sourceList;table.dataSource=self;table.delegate=self;table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle;sidebar.documentView=table
        stage.translatesAutoresizingMaskIntoConstraints=false;stage.wantsLayer=true;stage.layer?.backgroundColor=NSColor.black.cgColor;stage.layer?.cornerRadius=10;stage.layer?.masksToBounds=true
        title.font = .systemFont(ofSize:24,weight:.semibold);subtitle.textColor = .secondaryLabelColor
        let options=NSButton(title:"Options…",target:self,action:#selector(configure));options.bezelStyle = .rounded;options.keyEquivalent=",";options.keyEquivalentModifierMask=[.command]
        let fullscreen=NSButton(title:"Full Screen",target:self,action:#selector(fullScreen));fullscreen.bezelStyle = .rounded
        let settings=NSButton(title:"System Settings…",target:self,action:#selector(systemSettings));settings.bezelStyle = .rounded
        network.target=self;network.action=#selector(changeNetwork)
        wallpaperButton.target=self;wallpaperButton.action=#selector(showWallpaper);wallpaperButton.bezelStyle = .rounded
        let buttons=NSStackView(views:[options,fullscreen,settings,wallpaperButton,network]);buttons.spacing=12;buttons.translatesAutoresizingMaskIntoConstraints=false
        for view in [sidebar,stage,title,subtitle,buttons] {view.translatesAutoresizingMaskIntoConstraints=false;content.addSubview(view)}
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo:content.leadingAnchor),sidebar.topAnchor.constraint(equalTo:content.topAnchor),sidebar.bottomAnchor.constraint(equalTo:content.bottomAnchor),sidebar.widthAnchor.constraint(equalToConstant:230),
            title.leadingAnchor.constraint(equalTo:sidebar.trailingAnchor,constant:24),title.topAnchor.constraint(equalTo:content.topAnchor,constant:24),title.trailingAnchor.constraint(equalTo:content.trailingAnchor,constant:-24),
            subtitle.leadingAnchor.constraint(equalTo:title.leadingAnchor),subtitle.topAnchor.constraint(equalTo:title.bottomAnchor,constant:7),subtitle.trailingAnchor.constraint(equalTo:title.trailingAnchor),
            stage.leadingAnchor.constraint(equalTo:title.leadingAnchor),stage.trailingAnchor.constraint(equalTo:title.trailingAnchor),stage.topAnchor.constraint(equalTo:subtitle.bottomAnchor,constant:20),stage.bottomAnchor.constraint(equalTo:buttons.topAnchor,constant:-20),
            buttons.leadingAnchor.constraint(equalTo:title.leadingAnchor),buttons.bottomAnchor.constraint(equalTo:content.bottomAnchor,constant:-22)
        ])
        let menu=NSMenu(),item=NSMenuItem(),appMenu=NSMenu();appMenu.addItem(withTitle:"Quit Screensavers for Mac",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q");item.submenu=appMenu;menu.addItem(item);NSApp.mainMenu=menu
        table.selectRowIndexes(IndexSet(integer:kinds.firstIndex(of:.diagonals) ?? 0),byExtendingSelection:false)
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if smoke {DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {self.smokeCycle(0)}}
    }
    func numberOfRows(in tableView:NSTableView) -> Int {kinds.count}
    func tableView(_ tableView:NSTableView,viewFor tableColumn:NSTableColumn?,row:Int) -> NSView? {
        let label=NSTextField(labelWithString:kinds[row].title);label.font = .systemFont(ofSize:13,weight:.medium);return label
    }
    func tableViewSelectionDidChange(_ notification:Notification) {select()}
    private func select() {
        guard kinds.indices.contains(table.selectedRow),window != nil else {return}
        preview?.stopAnimation();preview?.removeFromSuperview();preview=nil
        let kind=kinds[table.selectedRow],store=SettingsStore(kind,defaults:smoke ? UserDefaults(suiteName:suite+kind.rawValue):nil)
        let scene:SaverScene
        if kind == .cityDrift {scene=CityDriftScene(store:store,networkEnabled:!smoke && network.state == .on,visitCache:smoke ? nil:CityVisitCache())}
        else if kind == .collectionShuffle {
            scene=CollectionShuffleScene(factory:{[weak self] kind in
                let settings=SettingsStore(kind,defaults:self?.smoke == true ? UserDefaults(suiteName:(self?.suite ?? "")+kind.rawValue):nil)
                return SceneFactory.make(kind,store:settings,networkEnabled:self?.smoke == false && self?.network.state == .on,isPreview:true)
            },settings:{[weak self] kind in SettingsStore(kind,defaults:self?.smoke == true ? UserDefaults(suiteName:(self?.suite ?? "")+kind.rawValue):nil).value})
        } else {scene=SceneFactory.make(kind,store:store,networkEnabled:false,isPreview:true)}
        title.stringValue=kind.title
        subtitle.stringValue=kind == .collectionShuffle ? "Choose your mix in Options. Each saver uses its own saved settings." : kind == .cityDrift ? "Preview cached and bundled maps. Online maps are optional." : "Explore the same artwork and settings used by the native screen saver."
        network.isHidden=kind != .cityDrift && kind != .collectionShuffle
        wallpaperButton.isHidden=kind != .diagonals
        guard let view=CollectionPreviewView(frame:stage.bounds,isPreview:true,kind:kind,scene:scene,settingsStore:store) else {return}
        view.autoresizingMask=[.width,.height];stage.addSubview(view);preview=view;view.startAnimation()
    }
    @objc private func configure() {guard window.attachedSheet == nil,let sheet=preview?.configureSheet else {return};window.beginSheet(sheet)}
    @objc private func fullScreen() {window.toggleFullScreen(nil)}
    @objc private func systemSettings() {if let url=URL(string:"x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension") {NSWorkspace.shared.open(url)}}
    @objc private func changeNetwork() {select()}
    @objc private func showWallpaper() {
        guard !smoke else {return}
        if wallpaper == nil {
            let controller=WallpaperController();wallpaper=controller
            controller.statusChanged = { [weak self] message in
                guard let self else {return};self.wallpaperStatus.stringValue=message
                self.pairingToggle.state=self.wallpaper?.enabled == true ? .on:.off
                self.restoreWallpaperButton?.isEnabled=self.wallpaper?.canRestore == true
            }
        }
        if let wallpaperPanel {wallpaperPanel.makeKeyAndOrderFront(nil);return}
        let panel=NSWindow(contentRect:NSRect(x:0,y:0,width:580,height:300),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        panel.title="Diagonals Wallpaper Prototype";panel.isReleasedWhenClosed=false
        pairingToggle.target=self;pairingToggle.action=#selector(changePairing)
        slowdownToggle.target=self;slowdownToggle.action=#selector(changeSlowdown);slowdownToggle.state = .on
        let explanation=NSTextField(wrappingLabelWithString:"Pairing uses new Diagonals screen-saver sessions on connected displays. Keep this app open; closing its main window keeps pairing active. No login item is installed. Updates affect the current Space. Restore is available until you quit; Apple dynamic wallpaper restoration may be incomplete.")
        let preview=NSButton(title:"Preview Transition",target:self,action:#selector(previewWallpaper))
        let desktop=NSButton(title:"Try on This Desktop",target:self,action:#selector(tryWallpaper))
        let restore=NSButton(title:"Restore Previous",target:self,action:#selector(restoreWallpaper));restore.isEnabled=wallpaper?.canRestore == true;restoreWallpaperButton=restore
        for button in [preview,desktop,restore] {button.bezelStyle = .rounded}
        let buttons=NSStackView(views:[preview,desktop,restore]);buttons.spacing=10
        let stack=NSStackView(views:[pairingToggle,slowdownToggle,explanation,buttons,wallpaperStatus]);stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=16;stack.translatesAutoresizingMaskIntoConstraints=false
        panel.contentView!.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:panel.contentView!.leadingAnchor,constant:20),stack.trailingAnchor.constraint(equalTo:panel.contentView!.trailingAnchor,constant:-20),stack.topAnchor.constraint(equalTo:panel.contentView!.topAnchor,constant:20),stack.bottomAnchor.constraint(lessThanOrEqualTo:panel.contentView!.bottomAnchor,constant:-20),explanation.widthAnchor.constraint(equalTo:stack.widthAnchor),wallpaperStatus.widthAnchor.constraint(equalTo:stack.widthAnchor)])
        wallpaperPanel=panel;panel.center();panel.makeKeyAndOrderFront(nil)
    }
    private func currentWallpaperCheckpoint() -> WallpaperCheckpoint? {
        (preview?.scene as? WallpaperSource)?.wallpaperCheckpoint()
    }
    @objc private func changePairing() {wallpaper?.setEnabled(pairingToggle.state == .on)}
    @objc private func changeSlowdown() {wallpaper?.slowToFreeze=slowdownToggle.state == .on}
    @objc private func previewWallpaper() {
        guard let checkpoint=currentWallpaperCheckpoint() else {wallpaperStatus.stringValue="Select Diagonals in the collection first.";return}
        wallpaper?.preview(checkpoint)
    }
    @objc private func tryWallpaper() {
        guard let checkpoint=currentWallpaperCheckpoint(),let screen=window.screen ?? NSScreen.main,let display=WallpaperTransport.displayID(screen) else {return}
        wallpaperPanel?.orderOut(nil);window.miniaturize(nil)
        wallpaper?.showOnDesktop(checkpoint,display:display)
    }
    @objc private func restoreWallpaper() {wallpaper?.restore()}
    func windowDidMiniaturize(_ notification:Notification) {preview?.stopAnimation()}
    func windowDidDeminiaturize(_ notification:Notification) {preview?.startAnimation()}
    func windowWillClose(_ notification:Notification) {preview?.stopAnimation();preview?.removeFromSuperview();preview=nil}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool {wallpaper?.enabled != true}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool) -> Bool {window.makeKeyAndOrderFront(nil);if preview == nil {select()};return true}
    func applicationWillTerminate(_ notification:Notification) {wallpaper?.stop();preview?.stopAnimation();if smoke {for kind in SaverKind.allCases {UserDefaults.standard.removePersistentDomain(forName:suite+kind.rawValue)}}}
    private func smokeCycle(_ index:Int) {
        guard index<kinds.count else {print("Collection app: \(index) previews and Options sheets passed offline.");NSApp.terminate(nil);return}
        table.selectRowIndexes(IndexSet(integer:index),byExtendingSelection:false)
        waitForFrame(index, attempt: 0)
    }
    private func waitForFrame(_ index: Int, attempt: Int) {
        guard preview?.receivedFrame == true else {
            precondition(attempt < 50, "Collection preview must advance")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.waitForFrame(index, attempt: attempt + 1)
            }
            return
        }
        configure();guard let sheet=window.attachedSheet else {fatalError("Missing collection Options")}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) {
            sheet.cancelOperation(nil)
            precondition(self.window.attachedSheet == nil,"Collection Options must detach")
            self.preview?.stopAnimation();self.preview?.startAnimation()
            self.smokeCycle(index+1)
        }
    }
}
let app=NSApplication.shared,delegate=CollectionDelegate();app.setActivationPolicy(.regular);app.delegate=delegate;app.run()
