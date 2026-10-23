import Foundation
import Darwin

struct CommonplaceNotebook: Equatable {
    let id: String
    let days: Int
    let batches: Int
    let firstDate: String?
    let lastDate: String?
    let invalidFiles: Int
    var title: String {
        let range = firstDate.map { "\($0) – \(lastDate ?? $0)" } ?? "Empty notebook"
        return "\(id == "active" ? "Current" : "Saved") · \(days) days · \(range)\(invalidFiles > 0 ? " · \(invalidFiles) unreadable files" : "")"
    }
}

struct CommonplaceNotebookBackup: Codable {
    let version: Int
    let batches: [CommonplaceBundle]
    static let maximumBytes = 64 * 1024 * 1024
}

extension CommonplaceArchive {
    private func notebookDirectory(_ id:String) throws -> URL {
        guard id == "active" || (id.hasPrefix("saved-") && UUID(uuidString:String(id.dropFirst(6))) != nil) else {throw CommonplaceContentError.invalid("notebook identifier")}
        let url=root.appendingPathComponent(id,isDirectory:true)
        let values=try url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard values.isDirectory == true,values.isSymbolicLink != true else {throw CommonplaceContentError.invalid("notebook folder")}
        return url
    }
    private func batches(in id:String) throws -> ([CommonplaceBundle],Int) {
        let directory=try notebookDirectory(id)
        let files=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey],options:[.skipsHiddenFiles])
        guard files.count<=4096 else {throw CommonplaceContentError.invalid("notebook exceeds 4096 batches")}
        var result:[CommonplaceBundle]=[],invalid=0,total=0,dates=Set<String>()
        for file in files.sorted(by:{$0.lastPathComponent<$1.lastPathComponent}) {
            // Atomic-write leftovers are not notebooks; report unexpected files rather than hiding them.
            do {
                let values=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard file.pathExtension == "json",values.isRegularFile == true,values.isSymbolicLink != true,
                      (values.fileSize ?? Int.max)<=CommonplaceBundle.maximumBytes else {throw CommonplaceContentError.invalid("batch file")}
                total += values.fileSize ?? 0
                guard total<=CommonplaceNotebookBackup.maximumBytes else {throw CommonplaceContentError.invalid("notebook size")}
                let data=try Data(contentsOf:file),raw=try JSONDecoder().decode(CommonplaceBundle.self,from:data)
                let refs=Set(raw.days.flatMap(\.entries).compactMap(\.replyTo)).subtracting(Set(raw.days.flatMap(\.entries).map(\.id)))
                let batch=try CommonplaceBundle.decode(data,expectedDates:raw.days.map(\.date),knownIDs:refs)
                guard batch.days.allSatisfy({!dates.contains($0.date)}) else {throw CommonplaceContentError.duplicate}
                dates.formUnion(batch.days.map(\.date));result.append(batch)
            } catch {invalid+=1}
        }
        return (result,invalid)
    }
    func checkCurrentNotebook() throws {
        guard FileManager.default.fileExists(atPath:root.appendingPathComponent("active").path) else {return}
        let (_,invalid)=try batches(in:"active")
        guard invalid == 0 else {throw CommonplaceContentError.invalid("Notebook needs attention: unreadable or duplicate batches. Use Manage Notebooks before generating more content.")}
    }
    func notebooks() -> [CommonplaceNotebook] {
        let children=(try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []
        return children.compactMap {url in
            let id=url.lastPathComponent
            guard let (batches,invalid)=try? batches(in:id) else {return nil}
            let dates=batches.flatMap(\.days).map(\.date).sorted()
            return CommonplaceNotebook(id:id,days:dates.count,batches:batches.count,firstDate:dates.first,lastDate:dates.last,invalidFiles:invalid)
        }.sorted {a,b in a.id == "active" ? true:b.id == "active" ? false:(a.lastDate ?? "")>(b.lastDate ?? "")}
    }
    /// Generation and restore share the same cross-process lease. Atomic exchange
    /// keeps both lineages intact even if the app exits immediately after the swap.
    func restoreNotebook(_ id:String) throws {
        guard id != "active" else {return}
        let lease=try acquireGenerationLease();defer {withExtendedLifetime(lease) {}}
        let saved=try notebookDirectory(id),(_,invalid)=try batches(in:id)
        guard invalid == 0 else {throw CommonplaceContentError.invalid("Restore refused: notebook has unreadable batches. Keep the original files for recovery.")}
        let current=root.appendingPathComponent("active",isDirectory:true)
        if FileManager.default.fileExists(atPath:current.path) {
            _ = try notebookDirectory("active")
            guard renameatx_np(AT_FDCWD,saved.path,AT_FDCWD,current.path,UInt32(RENAME_SWAP)) == 0 else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        } else {try FileManager.default.moveItem(at:saved,to:current)}
    }
    /// A text notebook backup, not a copy of caches, account files, or credentials.
    /// Fails as a unit if a batch is unreadable; never reports a partial export as success.
    func exportNotebook(_ id:String) throws -> Data {
        let lease=try acquireGenerationLease();defer {withExtendedLifetime(lease) {}}
        let (batches,invalid)=try batches(in:id)
        guard invalid == 0 else {throw CommonplaceContentError.invalid("Backup refused: notebook has unreadable batches. Original files are unchanged.")}
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let data=try encoder.encode(CommonplaceNotebookBackup(version:1,batches:batches))
        guard data.count<=CommonplaceNotebookBackup.maximumBytes else {throw CommonplaceContentError.invalid("backup size")}
        return data
    }
    /// Import is additive. A validated backup appears as a saved notebook; users
    /// explicitly restore it later. No date-based merges or silent replacements.
    @discardableResult func importNotebook(_ data:Data) throws -> String {
        guard data.count<=CommonplaceNotebookBackup.maximumBytes else {throw CommonplaceContentError.invalid("backup size")}
        let backup=try JSONDecoder().decode(CommonplaceNotebookBackup.self,from:data)
        guard backup.version == 1,!backup.batches.isEmpty,backup.batches.count<=4096 else {throw CommonplaceContentError.invalid("backup version or batch count")}
        var dates=Set<String>(),ids=Set<String>(),validated:[Data]=[]
        for batch in backup.batches {
            let encoded=try JSONEncoder().encode(batch)
            let refs=Set(batch.days.flatMap(\.entries).compactMap(\.replyTo)).subtracting(Set(batch.days.flatMap(\.entries).map(\.id)))
            let value=try CommonplaceBundle.decode(encoded,expectedDates:batch.days.map(\.date),knownIDs:refs)
            for day in value.days {
                guard dates.insert(day.date).inserted else {throw CommonplaceContentError.duplicate}
                for entry in day.entries {guard ids.insert(entry.id).inserted else {throw CommonplaceContentError.duplicate}}
            }
            validated.append(encoded)
        }
        let lease=try acquireGenerationLease();defer {withExtendedLifetime(lease) {}}
        let stage=root.appendingPathComponent(".import-\(UUID().uuidString)",isDirectory:true)
        try FileManager.default.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? FileManager.default.removeItem(at:stage)}
        for (index,data) in validated.enumerated() {
            let date=backup.batches[index].days.last!.date
            let url=stage.appendingPathComponent("\(date)-\(UUID().uuidString).json")
            try data.write(to:url,options:.atomic);try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        }
        let id="saved-\(UUID().uuidString)";try FileManager.default.moveItem(at:stage,to:root.appendingPathComponent(id,isDirectory:true));return id
    }
}
