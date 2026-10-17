import AppKit

/// Small native sheets used by the new savers; scene-specific actions stay in
/// their own subclasses, outside the host's lifecycle.
class NotebookConfiguration: NSWindowController, SaverConfiguration, NSTextFieldDelegate {
    let store: SettingsStore
    let changed: (SaverSettings) -> Void
    var cursor: CGFloat = 0
    private var session: OptionsSession
    private var layoutObserver: ConfigurationLayoutObserver?
    private weak var revertButton: NSButton?
    private var actions: [ObjectIdentifier: (NSControl) -> Void] = [:]
    init(store: SettingsStore, changed: @escaping (SaverSettings) -> Void) {
        self.store = store; self.changed = changed; session = OptionsSession(store.value)
        super.init(window: ConfigurationWindow(contentRect: NSRect(x:0,y:0,width:520,height:650), styleMask:[.titled], backing:.buffered,defer:false))
        window?.title = store.kind.title; window?.isReleasedWhenClosed = false
        (window as? ConfigurationWindow)?.revertAndClose = { [weak self] in self?.cancelOperation(nil) }
        if let window { layoutObserver = ConfigurationLayoutObserver(window: window, preferredHeight: 650) }
    }
    required init?(coder: NSCoder) { nil }
    func prepareForPresentation() {
        guard let window, !window.isVisible, window.sheetParent == nil else { return }
        session = OptionsSession(store.value)
        rebuildContents(preservingScroll: false)
    }
    private func rebuildContents(preservingScroll: Bool = true) {
        guard let window else { return }
        let scrollOffset = preservingScroll ? ConfigurationPanelLayout.distanceFromTop(in: window) : 0
        actions.removeAll()
        window.contentView?.subviews.forEach { $0.removeFromSuperview() }; cursor = 594
        note(store.kind.title, height:38, size:23)
        populate()
        window.contentView?.addSubview(ConfigurationSupportFooter(kind:store.kind,frame:NSRect(x:26,y:55,width:468,height:24)))
        let revert = NSButton(title:"Revert Changes",target:self,action:#selector(revertSettings));revert.frame = NSRect(x:190,y:20,width:150,height:30);window.contentView?.addSubview(revert)
        let done = NSButton(title:"Done",target:self,action:#selector(finish));done.frame = NSRect(x:404,y:20,width:88,height:30);done.keyEquivalent = "\r";window.contentView?.addSubview(done)
        let reset = NSButton(title:"Restore Defaults",target:self,action:#selector(resetSettings));reset.frame = NSRect(x:24,y:20,width:150,height:30);window.contentView?.addSubview(reset)
        revert.identifier = NSUserInterfaceItemIdentifier("revert"); revertButton = revert
        reset.identifier = NSUserInterfaceItemIdentifier("reset"); done.identifier = NSUserInterfaceItemIdentifier("done")
        refreshDirtyState()
        ConfigurationPanelLayout.apply(to:window,preferredHeight:650,footerHeight:80,distanceFromTop:scrollOffset)
    }
    func populate() {}
    func note(_ text: String, height: CGFloat = 44, size: CGFloat = 12) {
        let label = NSTextField(wrappingLabelWithString:text);label.font = .systemFont(ofSize:size);label.textColor = size > 20 ? .labelColor:.secondaryLabelColor
        label.frame = NSRect(x:26,y:cursor-height+12,width:468,height:height);window?.contentView?.addSubview(label);cursor -= height
    }
    func row(_ title: String, id: String, control: NSControl, action: @escaping (NSControl) -> Void) {
        let label = NSTextField(labelWithString:title);label.frame = NSRect(x:26,y:cursor-24,width:170,height:24)
        control.identifier = NSUserInterfaceItemIdentifier(id)
        control.frame = NSRect(x:206,y:cursor-26,width:286,height:28);control.setAccessibilityLabel(title);control.target = self;control.action = #selector(update(_:))
        if let field = control as? NSTextField { field.delegate = self }
        window?.contentView?.addSubview(label);window?.contentView?.addSubview(control);actions[ObjectIdentifier(control)] = action;cursor -= 36
    }
    func choice<T: RawRepresentable & CaseIterable & Equatable>(_ title: String, id: String,
        key: WritableKeyPath<SaverSettings, T>, titles: [String]? = nil) where T.RawValue == String {
        let values = Array(T.allCases), popup = NSPopUpButton()
        popup.addItems(withTitles: titles ?? values.map { $0.rawValue.capitalized })
        popup.selectItem(at: values.firstIndex(of: store.value[keyPath: key]) ?? 0)
        row(title, id: id, control: popup) { [weak self] control in
            guard let self, let popup = control as? NSPopUpButton,
                  values.indices.contains(popup.indexOfSelectedItem) else { return }
            var value = self.store.value
            value[keyPath: key] = values[popup.indexOfSelectedItem]
            self.store.value = value; self.changed(self.store.value)
        }
    }
    func toggle(_ title: String, id: String, key: WritableKeyPath<SaverSettings, Bool>) {
        let control = NSButton(checkboxWithTitle: "", target: nil, action: nil)
        control.state = store.value[keyPath: key] ? .on : .off
        row(title, id: id, control: control) { [weak self] control in
            guard let self, let button = control as? NSButton else { return }
            var value = self.store.value; value[keyPath: key] = button.state == .on
            self.store.value = value; self.changed(self.store.value)
        }
    }
    func refreshDirtyState() { session.current = store.value; revertButton?.isEnabled = session.isDirty }
    func settingsDidChange() {}
    func controlTextDidEndEditing(_ notification:Notification) { if let field = notification.object as? NSTextField { update(field) } }
    @objc private func update(_ sender:NSControl) { actions[ObjectIdentifier(sender)]?(sender);settingsDidChange();refreshDirtyState() }
    func validateBeforeFinishing() -> Bool { true }
    @objc private func finish() {
        guard validateBeforeFinishing() else { return }
        window?.makeFirstResponder(nil);session.current = store.value;session.commit();dismiss(returnCode:.OK)
    }
    @objc private func resetSettings() {
        window?.makeFirstResponder(nil)
        session.reset();store.reset();changed(store.value);settingsDidChange();rebuildContents()
    }
    @objc private func revertSettings() {
        window?.makeFirstResponder(nil)
        session.revert();store.value = session.current
        changed(store.value);settingsDidChange();rebuildContents()
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        cancelOperation(control)
        return true
    }
    override func cancelOperation(_ sender: Any?) {
        window?.makeFirstResponder(nil)
        session.revert();store.value = session.current
        changed(store.value);settingsDidChange();dismiss(returnCode:.cancel)
    }
    func dismiss(returnCode: NSApplication.ModalResponse) {
        guard let window else { return }
        if let parent = window.sheetParent { parent.endSheet(window,returnCode:returnCode) }
        if NSApp.modalWindow === window { NSApp.stopModal(withCode:returnCode) }
        window.orderOut(nil)
    }
}
