import AppKit
import UniformTypeIdentifiers

/// Archive tools operate without an account or a generation request.
final class NotebookArchiveController:NSWindowController {
    private let archive:CommonplaceArchive
    private var items:[CommonplaceNotebook]=[]
    private let picker=NSPopUpButton()
    private let status=NSTextField(wrappingLabelWithString:"")
    init(archive:CommonplaceArchive) {
        self.archive=archive
        super.init(window:NSWindow(contentRect:NSRect(x:0,y:0,width:660,height:300),styleMask:[.titled,.closable],backing:.buffered,defer:false))
        window?.title="Commonplace Notebooks";window?.isReleasedWhenClosed=false
        guard let content=window?.contentView else {return}
        let title=NSTextField(labelWithString:"Your notebooks");title.font = .systemFont(ofSize:22,weight:.semibold);title.frame=NSRect(x:24,y:246,width:600,height:30);content.addSubview(title)
        picker.frame=NSRect(x:24,y:195,width:612,height:30);content.addSubview(picker)
        let note=NSTextField(wrappingLabelWithString:"Restore swaps the saved and current notebooks, preserving both. Backups contain all notebook text. Downloaded artwork and its cache stay on this Mac.");note.frame=NSRect(x:24,y:120,width:612,height:62);note.textColor = .secondaryLabelColor;content.addSubview(note)
        for (i,title,action) in [(0,"Restore…",#selector(restore)),(1,"Back Up Text…",#selector(backup)),(2,"Import Backup…",#selector(importBackup)),(3,"Refresh",#selector(refresh))] {
            let button=NSButton(title:title,target:self,action:action);button.bezelStyle = .rounded;button.frame=NSRect(x:24+CGFloat(i)*155,y:77,width:148,height:30);content.addSubview(button)
        }
        status.frame=NSRect(x:24,y:15,width:612,height:54);status.textColor = .secondaryLabelColor;content.addSubview(status);refresh()
    }
    required init?(coder:NSCoder) {nil}
    @objc private func refresh() {items=archive.notebooks();picker.removeAllItems();picker.addItems(withTitles:items.map(\.title));if items.isEmpty {picker.addItem(withTitle:"No saved notebooks yet")};status.stringValue="\(items.count) notebooks. Importing adds a saved notebook; it never replaces your current one."}
    private var selected:CommonplaceNotebook? {items.indices.contains(picker.indexOfSelectedItem) ? items[picker.indexOfSelectedItem]:nil}
    @objc private func restore() {
        guard let selected,selected.id != "active",let window else {return}
        let alert=NSAlert();alert.messageText="Restore this notebook?";alert.informativeText="\(selected.title)\nYour current notebook will remain available in this list.";alert.addButton(withTitle:"Restore");alert.addButton(withTitle:"Cancel")
        alert.beginSheetModal(for:window) {[weak self] result in guard let self,result == .alertFirstButtonReturn else {return};do {try self.archive.restoreNotebook(selected.id);self.refresh();self.status.stringValue="Notebook restored. Reopen Commonplace to use it."} catch {self.status.stringValue=error.localizedDescription}}
    }
    @objc private func backup() {
        guard let selected,let window else {return};let panel=NSSavePanel();panel.allowedContentTypes=[.json];panel.nameFieldStringValue="Commonplace-notebook.json"
        panel.beginSheetModal(for:window) {[weak self] result in guard let self,result == .OK,let url=panel.url else {return};do {try self.archive.exportNotebook(selected.id).write(to:url,options:.atomic);self.status.stringValue="All notebook text backed up."} catch {self.status.stringValue=error.localizedDescription}}
    }
    @objc private func importBackup() {
        guard let window else {return};let panel=NSOpenPanel();panel.allowedContentTypes=[.json];panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
        panel.beginSheetModal(for:window) {[weak self] result in
            guard let self,result == .OK,let url=panel.url else {return}
            do {let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max;guard size<=CommonplaceNotebookBackup.maximumBytes else {throw CommonplaceContentError.invalid("backup size")};try self.archive.importNotebook(Data(contentsOf:url));self.refresh();self.status.stringValue="Imported as a saved notebook. Select it and Restore when ready."} catch {self.status.stringValue=error.localizedDescription}
        }
    }
}
