import AppKit
import ScreenSaver
import UniformTypeIdentifiers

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
    private let wallpaperHeading = NSTextField(labelWithString: "")
    private let pairingToggle = NSButton(checkboxWithTitle: "Pair all four screen savers while this app runs", target: nil, action: nil)
    private let filesButton = NSButton(title: "Show Files", target: nil, action: nil)
    private let displayPicker = NSPopUpButton()
    private let motionPicker = NSSegmentedControl(labels: ["Freeze", "Slow 1.5 s", "Slow 3 s"], trackingMode: .selectOne, target: nil, action: nil)
    private let wallpaperStatus = NSTextField(wrappingLabelWithString: "Pairing is off. You can use the controls above without turning it on.")
    private let previewButton = NSButton(title: "Preview", target: nil, action: nil)
    private let exportButton = NSButton(title: "Save PNG…", target: nil, action: nil)
    private let desktopButton = NSButton(title: "Set Wallpaper", target: nil, action: nil)
    private let restoreWallpaperButton = NSButton(title: "Restore Previous", target: nil, action: nil)
    private var exporting = false
    private var preview:CollectionPreviewView?
    private let kinds=SaverKind.allCases.filter {$0 != .commonplace}
    private let smoke=CommandLine.arguments.contains("--smoke")
    private let suite="screensavers.collection-smoke.\(UUID().uuidString)"
    func applicationDidFinishLaunching(_ notification:Notification) {
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1160,height:760),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="Screensavers for Mac";window.minSize=NSSize(width:840,height:560);window.delegate=self;window.isReleasedWhenClosed=false;window.center()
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
        let menu = NSMenu(), item = NSMenuItem(), appMenu = NSMenu()
        let wallpaperItem = appMenu.addItem(withTitle: "Wallpaper…", action: #selector(showWallpaper), keyEquivalent: "")
        wallpaperItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Screensavers for Mac", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = appMenu; menu.addItem(item); NSApp.mainMenu = menu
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
        wallpaperButton.isHidden = kind.wallpaperStateType == nil
        guard let view=CollectionPreviewView(frame:stage.bounds,isPreview:true,kind:kind,scene:scene,settingsStore:store) else {return}
        view.autoresizingMask=[.width,.height];stage.addSubview(view);preview=view;view.startAnimation()
        refreshWallpaperControls()
    }
    @objc private func configure() {guard window.attachedSheet == nil,let sheet=preview?.configureSheet else {return};window.beginSheet(sheet)}
    @objc private func fullScreen() {window.toggleFullScreen(nil)}
    @objc private func systemSettings() {if let url=URL(string:"x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension") {NSWorkspace.shared.open(url)}}
    @objc private func changeNetwork() {select()}
    @objc private func showWallpaper() {
        if wallpaper == nil && !smoke {
            let controller = WallpaperController()
            wallpaper = controller
            controller.statusChanged = { [weak self] message in
                guard let self else { return }
                self.wallpaperStatus.stringValue = message
                self.pairingToggle.state = self.wallpaper?.enabled == true ? .on : .off
                self.restoreWallpaperButton.isEnabled = self.wallpaper?.canRestore == true
                self.refreshFilesButton()
            }
        }
        if let wallpaperPanel {
            refreshWallpaperControls()
            wallpaperPanel.makeKeyAndOrderFront(nil)
            return
        }
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 446),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        wallpaperHeading.font = .systemFont(ofSize: 17, weight: .semibold)
        let displayLabel = NSTextField(labelWithString: "Display")
        displayPicker.setAccessibilityLabel("Wallpaper display")
        displayPicker.widthAnchor.constraint(lessThanOrEqualToConstant: 350).isActive = true
        let displays = NSStackView(views: [displayLabel, displayPicker])
        let motionLabel = NSTextField(labelWithString: "Transition")
        motionPicker.setAccessibilityLabel("Wallpaper transition")
        motionPicker.selectedSegment = WallpaperController.Motion.gentle.rawValue
        motionPicker.target = self
        motionPicker.action = #selector(changeMotion)
        let motion = NSStackView(views: [motionLabel, motionPicker])
        let hint = NSTextField(wrappingLabelWithString: "Preview and Save PNG leave your desktop unchanged. Set Wallpaper changes the selected display in this Space. Reduce Motion skips the slowdown.")
        hint.textColor = .secondaryLabelColor
        previewButton.target = self
        previewButton.action = #selector(previewWallpaper)
        exportButton.target = self
        exportButton.action = #selector(exportWallpaper)
        desktopButton.target = self
        desktopButton.action = #selector(tryWallpaper)
        let actions = NSStackView(views: [previewButton, exportButton, desktopButton])
        pairingToggle.target = self
        pairingToggle.action = #selector(changePairing)
        let explanation = NSTextField(wrappingLabelWithString: "Quit System Settings to pair. When Diagonals, Dapple, Flourish or Paper Sky ends, its last scene becomes a still on that display. Changing Spaces turns pairing off. Restore before quitting this app. Dynamic wallpapers may lose their animation.")
        explanation.textColor = .secondaryLabelColor
        restoreWallpaperButton.target = self
        restoreWallpaperButton.action = #selector(restoreWallpaper)
        restoreWallpaperButton.isEnabled = false
        filesButton.target = self
        filesButton.action = #selector(showWallpaperFiles)
        filesButton.toolTip = "Open the folder of saved desktop images in Finder"
        let recovery = NSStackView(views: [restoreWallpaperButton, filesButton])
        wallpaperStatus.font = .systemFont(ofSize: 12)
        let divider = NSBox()
        divider.boxType = .separator
        let stack = NSStackView(views: [wallpaperHeading, displays, motion, hint, actions, divider,
                                        pairingToggle, explanation, recovery, wallpaperStatus])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false
        guard let content = panel.contentView else { return }
        content.addSubview(stack)
        for view in [hint, divider, explanation, wallpaperStatus] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -16)
        ])
        wallpaperPanel = panel
        refreshWallpaperControls()
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private var selectedDisplay: UInt32? {
        (displayPicker.selectedItem?.representedObject as? NSNumber)?.uint32Value
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        refreshWallpaperControls()
    }
    private func refreshWallpaperControls() {
        guard let wallpaperPanel else { return }
        let kind = preview?.store.kind
        if let kind, kind.wallpaperStateType != nil {
            wallpaperPanel.title = kind.title + " Wallpaper"
            wallpaperHeading.stringValue = "Use the current " + kind.title + " artwork"
        } else {
            wallpaperPanel.title = "Wallpaper"
            wallpaperHeading.stringValue = "Select Diagonals, Dapple, Flourish or Paper Sky"
        }
        refreshFilesButton()
        let selection = selectedDisplay ?? window.screen.flatMap(WallpaperTransport.displayID)
        displayPicker.removeAllItems()
        for (index, screen) in NSScreen.screens.enumerated() {
            guard let id = WallpaperTransport.displayID(screen) else { continue }
            let pixels = WallpaperRenderers.pixels(screen.frame.size, scale: screen.backingScaleFactor)
            displayPicker.addItem(withTitle: "\(index + 1). \(screen.localizedName)  ·  \(Int(pixels.width)) × \(Int(pixels.height))")
            displayPicker.lastItem?.representedObject = NSNumber(value: id)
            if id == selection { displayPicker.select(displayPicker.lastItem) }
        }
        let ready = kind?.wallpaperStateType != nil && preview?.scene is WallpaperSource && selectedDisplay != nil && !smoke
        previewButton.isEnabled = ready
        desktopButton.isEnabled = ready
        exportButton.isEnabled = ready && !exporting
        pairingToggle.isEnabled = !smoke
    }
    private func refreshFilesButton() {
        filesButton.isEnabled = wallpaper.map { FileManager.default.fileExists(atPath: $0.folder.path) } ?? false
    }
    @objc private func showWallpaperFiles() {
        guard let folder = wallpaper?.folder, filesButton.isEnabled else { return }
        NSWorkspace.shared.open(folder)
    }
    private func currentWallpaperCheckpoint() -> WallpaperCheckpoint? {
        guard let kind = preview?.store.kind, kind.wallpaperStateType != nil,
              let checkpoint = (preview?.scene as? WallpaperSource)?.wallpaperCheckpoint(), checkpoint.kind == kind.rawValue else {
            wallpaperStatus.stringValue = "The artwork isn’t ready. Wait for the preview and try again."
            return nil
        }
        return checkpoint
    }
    @objc private func changePairing() { wallpaper?.setEnabled(pairingToggle.state == .on) }
    @objc private func changeMotion() {
        wallpaper?.motion = WallpaperController.Motion(rawValue: motionPicker.selectedSegment) ?? .gentle
    }
    @objc private func previewWallpaper() {
        guard let checkpoint = currentWallpaperCheckpoint(), let display = selectedDisplay,
              let screen = SystemWallpaperDesktop.screen(display) else { return }
        wallpaper?.preview(checkpoint, aspect: screen.frame.size)
    }
    @objc private func tryWallpaper() {
        guard let checkpoint = currentWallpaperCheckpoint(), let display = selectedDisplay else { return }
        wallpaper?.showOnDesktop(checkpoint, display: display)
    }
    @objc private func exportWallpaper() {
        guard !smoke, !exporting, let panel = wallpaperPanel, let checkpoint = currentWallpaperCheckpoint(),
              let display = selectedDisplay, let screen = SystemWallpaperDesktop.screen(display) else { return }
        let size = screen.frame.size, scale = screen.backingScaleFactor
        let pixels = WallpaperRenderers.pixels(size, scale: scale)
        let name = SaverKind(rawValue: checkpoint.kind)?.title ?? "Wallpaper"
        let save = NSSavePanel()
        save.allowedContentTypes = [.png]
        save.nameFieldStringValue = "\(name)-\(Int(pixels.width))x\(Int(pixels.height)).png"
        save.beginSheetModal(for: panel) { [weak self] response in
            guard let self, response == .OK, let url = save.url else { return }
            guard let image = WallpaperRenderers.make(checkpoint)?.image(size: size, scale: scale, offset: 0) else {
                self.wallpaperStatus.stringValue = WallpaperError.imageFailed.localizedDescription
                return
            }
            self.exporting = true
            self.exportButton.isEnabled = false
            _ = WallpaperPNG.prepare(image) { [weak self] result in
                guard let self else { return }
                defer { self.exporting = false; self.refreshWallpaperControls() }
                do {
                    try result.get().write(to: url, options: .atomic)
                    self.wallpaperStatus.stringValue = "Saved \(url.lastPathComponent)."
                } catch { self.wallpaperStatus.stringValue = error.localizedDescription }
            }
        }
    }
    @objc private func restoreWallpaper() { wallpaper?.restore() }
    func windowDidMiniaturize(_ notification:Notification) {preview?.stopAnimation()}
    func windowDidDeminiaturize(_ notification:Notification) {preview?.startAnimation()}
    func windowWillClose(_ notification:Notification) {
        preview?.stopAnimation(); preview?.removeFromSuperview(); preview=nil
        refreshWallpaperControls()
    }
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
        let kind = kinds[index]
        let supported = kind.wallpaperStateType != nil
        precondition(wallpaperButton.isHidden == !supported && (preview?.scene is WallpaperSource) == supported)
        if supported {
            precondition(currentWallpaperCheckpoint()?.kind == kind.rawValue)
            showWallpaper()
            guard let panel = wallpaperPanel, let content = panel.contentView else { fatalError("Missing wallpaper panel") }
            precondition(panel.title == kind.title + " Wallpaper" && wallpaperHeading.stringValue.contains(kind.title))
            content.layoutSubtreeIfNeeded()
            precondition(wallpaper == nil && !desktopButton.isEnabled && !pairingToggle.isEnabled)
            precondition(content.bounds.contains(wallpaperStatus.convert(wallpaperStatus.bounds, to: content)))
            if let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) {
                content.cacheDisplay(in: content.bounds, to: rep)
                // The controls use translucent system colors. Include the
                // window background so the offline review matches the panel.
                if let graphics = NSGraphicsContext(bitmapImageRep: rep) {
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = graphics
                    NSColor.windowBackgroundColor.setFill()
                    content.bounds.fill(using: .destinationOver)
                    NSGraphicsContext.restoreGraphicsState()
                }
                let folder = URL(fileURLWithPath: "build/smoke/wallpaper", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? rep.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(kind.rawValue)-panel.png"))
            }
            panel.close()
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
