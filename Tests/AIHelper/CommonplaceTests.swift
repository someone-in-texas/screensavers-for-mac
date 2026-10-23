import Foundation

func testCommonplace() throws {
    try testNotebookManagement()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("commonplace-tests-"+UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:root) }
    let archive = CommonplaceArchive(root:root)
    let now = Date(timeIntervalSince1970:1_800_000_000)
    var calendar = Calendar(identifier:.gregorian);calendar.timeZone = TimeZone(secondsFromGMT:0)!
    expect(archive.load().isEmpty && !FileManager.default.fileExists(atPath:root.path),"read-only archive does not create files")
    let dates = archive.requestedDates(now:now,calendar:calendar)
    expect(dates.count == 5 && dates == dates.sorted(),"first run has five consecutive dates")
    func bundle(_ dates:[String],prefix:String = "") throws -> Data {
        let days = dates.map { day in CommonplaceDay(date:day,title:"A useful note",entries:(0..<10).map { CommonplaceEntry(id:prefix+day+"-\($0)",kind:.observation,text:"An ordinary detail worth keeping.",tags:["detail"],replyTo:nil) },hooks:["An unanswered question"],sourceConcepts:["fern study"],fictional:true) }
        return try JSONEncoder().encode(CommonplaceBundle(schemaVersion:1,days:days))
    }
    var lock: CommonplaceGenerationLease? = try archive.acquireGenerationLease()
    do { _ = try archive.acquireGenerationLease();expect(false,"second process must not generate concurrently") } catch { expect(true,"lease excludes competing writers") }
    try archive.commit(bundle(dates),dates:dates,knownIDs:[])
    expect(archive.load().count == 5 && archive.requestedDates(now:now,calendar:calendar).isEmpty,"bootstrap committed once and same day is idempotent")
    do { try archive.commit(bundle(dates),dates:dates,knownIDs:[]);expect(false,"duplicate batch rejected") } catch { expect(true,"duplicate batch rejected") }
    for day in 1...365 {
        let next = calendar.date(byAdding:.day,value:day,to:now)!, requested = archive.requestedDates(now:next,calendar:calendar)
        expect(requested.count == 1,"only one day after bootstrap")
        try archive.commit(bundle(requested),dates:requested,knownIDs:[])
    }
    expect(archive.files().count == 366 && archive.load().count<=68,"working set bounded while all 370 days remain on disk")
    expect(archive.contains(date:dates[1]) && archive.requestedDates(now:now,calendar:calendar).isEmpty,"old date stays idempotent after large archive or clock rollback")
    expect(archive.load().contains(where:{ $0.date < CommonplaceArchive.dayKey(now.addingTimeInterval(86400*90),calendar:calendar) }),"old content remains eligible")
    let bad = Data("{\"schemaVersion\":1,\"days\":[]}".utf8)
    let prior = archive.files().count
    do { try archive.commit(bad,dates:["2027-05-01"],knownIDs:[]);expect(false,"invalid JSON structure rejected") } catch { expect(archive.files().count == prior,"invalid response leaves archive intact") }
    expect(!CommonplaceArchive.validDate("2026-02-30") && CommonplaceArchive.validDate("2028-02-29"),"strict real calendar dates")
    try archive.archiveLineage();expect(archive.load().isEmpty && archive.requestedDates(now:now,calendar:calendar).count == 5,"reset begins new five-day lineage")
    let saved = try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil).filter { $0.lastPathComponent.hasPrefix("saved-") }
    expect(saved.count == 1 && (try? FileManager.default.contentsOfDirectory(at:saved[0],includingPropertiesForKeys:nil).count) == prior,"reset preserves all previous batches")
    lock = nil
    withExtendedLifetime(lock) {}

    func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject:object) }
    let publicRecord:[String:Any] = ["id":163994,"title":"Protea study","share_license_status":"CC0","url":"https://www.clevelandart.org/art/2005.336","images":["web":["url":"https://openaccess-cdn.clevelandart.org/2005.336/2005.336_web.jpg"]]]
    let publicData = try JSONSerialization.data(withJSONObject:["data":[publicRecord]])
    expect(ArchiveProvider.cleveland.candidates(publicData).count == 1,"verified per-item CC0 source accepted")
    for (key,value) in [("share_license_status","Copyrighted"),("url","https://untrusted.test/item")] {
        var record = publicRecord;record[key] = value
        expect(ArchiveProvider.cleveland.candidates(json(["data":[record]])).isEmpty,"rights and source origin enforced")
    }
    var redirectedImage = publicRecord;redirectedImage["images"] = ["web":["url":"http://localhost/private"]]
    expect(ArchiveProvider.cleveland.candidates(json(["data":[redirectedImage]])).isEmpty,"model/local image URLs cannot enter source pipeline")
    let chicago:[String:Any] = ["id":125577,"title":"Fern study","is_public_domain":true,"image_id":"047e93a7-0ee1-0b36-7ef0-db30bf5badca"]
    expect(ArchiveProvider.chicago.candidates(json(["data":[chicago]])).count == 1,"Chicago public-domain record accepted")
    var restricted = chicago;restricted["is_public_domain"] = false
    expect(ArchiveProvider.chicago.candidates(json(["data":[restricted]])).isEmpty,"copyrighted image excluded despite search filter")
    expect(ArchiveProvider.chicago.candidates(Data("malformed".utf8)).isEmpty,"malformed source response ignored")

    var unsafe = publicRecord;unsafe["title"] = "Battle with a bloodied bird"
    expect(ArchiveProvider.cleveland.candidates(json(["data":[unsafe]])).isEmpty,"ambient source filter excludes disturbing subjects")
    final class FailedSource: ArchiveHTTP {
        var calls = 0
        func get(_ url:URL,limit:Int,completion:@escaping (Result<Data,Error>)->Void) { calls += 1;completion(.failure(CommonplaceContentError.invalid("offline"))) }
    }
    let failedHTTP = FailedSource(),collector = CommonplaceSourceCollector(root:root,http:failedHTTP)
    var finished = false;collector.collect(concepts:["fern study","machine"]) { finished = true }
    expect(finished && !collector.busy && failedHTTP.calls == 2,"unavailable sources finish within bounded attempts")
    expect(archive.load().isEmpty,"source failure cannot modify daily content")
    let sample = try CommonplaceBundle.decode(bundle(dates),expectedDates:dates)
    expect(CommonplaceArchive.repeatedFraction(sample.days,previous:sample.days) == 1,"novelty rejects verbatim recent days")
    let transport = FakeTransport(), connection = CodexConnection(transport:transport)
    let session = HelperSession(connection:connection,workspace:root.appendingPathComponent("empty"),openBrowser:{ _ in false })
    let coordinator = CommonplaceCoordinator(archive:archive,collectSources:false)
    session.connect();transport.respond([:]);transport.respond(["account":["type":"chatgpt"]])
    coordinator.generate(session:session,settings:CommonplaceSettings(),now:now)
    expect(coordinator.busy && transport.method == "thread/start","coordinator starts one bounded request")
    let requestCount = transport.messages.count
    coordinator.generate(session:session,settings:CommonplaceSettings(),now:now)
    expect(transport.messages.count == requestCount,"repeated requests coalesce during generation")
    transport.respond(["thread":["id":"notebook"]]);transport.respond(["turn":["id":"turn"]])
    let generatedDates = archive.requestedDates(now:now)
    transport.notify("item/completed",["threadId":"notebook","item":["type":"agentMessage","text":String(data:try bundle(generatedDates),encoding:.utf8)!]])
    transport.notify("turn/completed",["threadId":"notebook","turn":["status":"completed"]])
    expect(!coordinator.busy && archive.load().count == 5,"successful structured response atomically creates first notebook")
    coordinator.generate(session:session,settings:CommonplaceSettings(),now:now)
    expect(transport.messages.count == requestCount+1,"saved day never creates another model request")
    session.close()
}


private func testNotebookManagement() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("notebook-management-"+UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let archive=CommonplaceArchive(root:root)
    func batch(_ date:String) throws -> Data {
        let day=CommonplaceDay(date:date,title:"Archive test",entries:(0..<10).map {CommonplaceEntry(id:date+"-note-\($0)",kind:.observation,text:"A different ordinary observation \($0).",tags:["detail"],replyTo:nil)},hooks:["A question"],sourceConcepts:["fern study"],fictional:true)
        return try JSONEncoder().encode(CommonplaceBundle(schemaVersion:1,days:[day]))
    }
    expect(archive.notebooks().isEmpty && !FileManager.default.fileExists(atPath:root.path),"notebook inventory is read-only")
    do {let lease=try archive.acquireGenerationLease();defer {withExtendedLifetime(lease) {}};try archive.commit(batch("2026-10-20"),dates:["2026-10-20"],knownIDs:[])}
    let original=try archive.exportNotebook("active")
    let imported=try archive.importNotebook(original)
    expect(archive.contains(date:"2026-10-20") && archive.notebooks().count == 2,"backup import is additive")
    do {let lease=try archive.acquireGenerationLease();defer {withExtendedLifetime(lease) {}};try archive.commit(batch("2026-10-21"),dates:["2026-10-21"],knownIDs:[])}
    try archive.restoreNotebook(imported)
    expect(archive.load().count == 1 && archive.notebooks().first(where:{$0.id==imported})?.days == 2,"restore atomically preserves previous active notebook")
    try archive.restoreNotebook(imported)
    expect(archive.load().count == 2,"restore is reversible")
    do {
        let lease=try archive.acquireGenerationLease();defer {withExtendedLifetime(lease) {}}
        do {try archive.restoreNotebook(imported);expect(false,"restore must respect generation lease")} catch {expect(true,"restore excludes in-flight generation")}
        do {_ = try archive.importNotebook(original);expect(false,"import must respect generation lease")} catch {expect(true,"import excludes in-flight generation")}
    }
    let prior=archive.notebooks()
    for data in [Data("{}".utf8),Data("{\"version\":2,\"batches\":[]}".utf8)] {
        do {_ = try archive.importNotebook(data);expect(false,"invalid backup must fail")} catch {expect(archive.notebooks()==prior,"invalid backup leaves all notebooks intact")}
    }
    let decoded=try JSONDecoder().decode(CommonplaceNotebookBackup.self,from:original)
    let duplicate=try JSONEncoder().encode(CommonplaceNotebookBackup(version:1,batches:decoded.batches+decoded.batches))
    do {_ = try archive.importNotebook(duplicate);expect(false,"duplicate dates must fail")} catch {expect(archive.notebooks()==prior,"duplicate backup is not partially published")}
    do {try archive.restoreNotebook("../outside");expect(false,"path traversal must fail")} catch {expect(true,"restore restricts notebook identifiers")}
    let link="saved-"+UUID().uuidString
    try FileManager.default.createSymbolicLink(at:root.appendingPathComponent(link),withDestinationURL:root.appendingPathComponent("active"))
    expect(!archive.notebooks().contains(where:{$0.id==link}),"inventory rejects symlink notebooks")
    do {try archive.restoreNotebook(link);expect(false,"symlink restore must fail")} catch {expect(true,"restore rejects symlink directory")}
    try Data("damaged".utf8).write(to:root.appendingPathComponent("active/bad.json"))
    do {try archive.checkCurrentNotebook();expect(false,"damaged notebook must block new generation")} catch {expect(true,"damaged archive requests repair before generation")}
    expect(archive.notebooks().first?.invalidFiles == 1,"corrupt batch is visible in inventory")
    do {_ = try archive.exportNotebook("active");expect(false,"partial backup must not report success")} catch {expect(archive.contains(date:"2026-10-21"),"failed backup preserves valid original content")}
}
