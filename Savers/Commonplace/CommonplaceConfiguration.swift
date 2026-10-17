import AppKit
final class CommonplaceConfiguration: NotebookConfiguration {
    private var sourcesWindow: NSWindow?
    var archive: CommonplaceArchive?
    override func populate() {
        choice("Theme",id:"commonplaceTheme",key:\.commonplace.theme,titles:CommonplaceTheme.allCases.map(\.title))
        choice("Pace",id:"commonplacePace",key:\.commonplace.pace)
        choice("Page density",id:"commonplaceDensity",key:\.commonplace.density)
        toggle("Original writing",id:"commonplaceOriginalWriting",key:\.commonplace.originalWriting)
        toggle("Historical images",id:"commonplaceHistoricalImages",key:\.commonplace.historicalImages)
        toggle("Sketches & diagrams",id:"commonplaceDiagrams",key:\.commonplace.diagrams)
        toggle("Verified quotations",id:"commonplaceQuotations",key:\.commonplace.quotations)
        let interests = NSTextField(string:store.value.commonplace.interests.joined(separator:", "))
        row("Interests",id:"interests",control:interests) { [weak self] c in
            guard let self,let field = c as? NSTextField else { return };var value = self.store.value
            value.commonplace.interests = field.stringValue.components(separatedBy:",").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) };self.store.value = value;self.changed(value)
        }
        let setup = NSButton(title:"Set Up ChatGPT…",target:nil,action:nil)
        row("AI notebook",id:"setup",control:setup) { [weak self] _ in self?.activateHelper() }
        let sources = NSButton(title:"View Sources & Credits…",target:nil,action:nil)
        row("Archive",id:"sources",control:sources) { [weak self] _ in self?.showSources() }
        let days = archive?.load() ?? []
        note(Self.playbackStatus(days: days),height:52)
    }
    static func playbackStatus(days: [CommonplaceDay]) -> String {
        let status = days.map(\.date).max().map { "Saved notebook days available. Latest saved day: \($0)." }
            ?? "Starter notebook only. No valid saved days are available."
        return status + " Playback is offline. Set up the separate helper to add new days."
    }
    override func settingsDidChange() {
        guard let archive else { return }
        let url = archive.root.appendingPathComponent("preferences.json")
        // Only bridge settings after explicit setup created the helper preferences.
        guard FileManager.default.fileExists(atPath:url.path) else { return }
        do { try JSONEncoder().encode(store.value.commonplace.sanitized()).write(to:url,options:.atomic) }
        catch { showError(error.localizedDescription) }
    }
    override func dismiss(returnCode:NSApplication.ModalResponse) { sourcesWindow?.close();sourcesWindow = nil;super.dismiss(returnCode:returnCode) }
    private func showSources() {
        let library = CommonplaceLibrary(archive:archive)
        var credits = "COMMONPLACE — SOURCES & CREDITS\n\nNotebook passages and original study diagrams are fictional, including the starter notebook. Generated search ideas are never presented as verified quotations or historical facts.\n\n"
        for item in library.artifacts.map({ $0.0 }) { credits += item.attribution+"\n"+item.sourceURL.absoluteString+"\n"+item.licenseURL.absoluteString+"\n\n" }
        credits += "VERIFIED PUBLIC-DOMAIN EXTRACTS\n\n"
        for quote in CommonplaceQuotation.verified { credits += quote.attribution+"\n"+quote.source.absoluteString+"\n\n" }
        let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:620,height:460),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        panel.title = "Commonplace Sources";panel.isReleasedWhenClosed = false
        let scroll = NSScrollView(frame:panel.contentView!.bounds);scroll.autoresizingMask = [.width,.height];scroll.hasVerticalScroller = true
        let text = NSTextView(frame:scroll.bounds);text.isEditable = false;text.isSelectable = true;text.font = .systemFont(ofSize:13);text.textContainerInset = CGSize(width:20,height:20);text.string = credits;text.isVerticallyResizable = true;text.autoresizingMask = [.width];text.textContainer?.widthTracksTextView = true
        scroll.documentView = text;panel.contentView?.addSubview(scroll);sourcesWindow = panel;panel.center();panel.makeKeyAndOrderFront(nil)
    }
    private func activateHelper() {
        do {
            let archive = CommonplaceArchive()
            let lock = try archive.acquireGenerationLease();defer { withExtendedLifetime(lock) {} }
            try JSONEncoder().encode(store.value.commonplace.sanitized()).write(to:archive.root.appendingPathComponent("preferences.json"),options:.atomic)
        } catch { showError(error.localizedDescription);return }
        let installed = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Screensavers AI Helper.app")
        let sibling = Bundle(for:CommonplaceScene.self).bundleURL.deletingLastPathComponent().appendingPathComponent("Screensavers AI Helper.app")
        guard let url = [installed,sibling].first(where:{ Bundle(url:$0)?.bundleIdentifier == "com.someoneintexas.screensavers.aihelper" }) else {
            showError("Install the separate AI pack to add Screensavers AI Helper. Commonplace continues to work offline.");return
        }
        let configuration = NSWorkspace.OpenConfiguration();configuration.arguments = ["--ai-saver",SaverKind.commonplace.identifier]
        NSWorkspace.shared.openApplication(at:url,configuration:configuration) { [weak self] _,error in
            if let error { DispatchQueue.main.async { self?.showError(error.localizedDescription) } }
        }
    }
    private func showError(_ message:String) { let alert = NSAlert();alert.messageText = "Commonplace setup";alert.informativeText = message;if let window { alert.beginSheetModal(for:window) } }
}
