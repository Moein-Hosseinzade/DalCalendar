import Foundation

private final class Fixture: URLProtocol {
    static var rows:[[String:Any]] = []
    static var writes = 0
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let method = request.httpMethod!
        var reply:[String:Any] = [:]; var status = 200
        if request.url?.host == "www.googleapis.com", method == "GET" {
            if request.url!.path.hasSuffix("calendarList") {
                reply = ["items":[["primary":true,"id":"main","accessRole":"owner"],["selected":true,"id":"shared","accessRole":"reader"]]]
            } else {
                let isShared = request.url!.path.contains("/shared/")
                reply = ["items":[["id":"same-id","etag":"1","summary":isShared ? "Read only" : "Meeting",
                                   "start":["date":"2026-11-30"],"end":["date":"2026-12-01"]]]]
            }
        } else { switch method {
        case "GET": reply = ["items":Self.rows]
        case "POST","PATCH":
            let stream = request.httpBodyStream
            var bytes = request.httpBody ?? Data()
            if let stream {
                stream.open(); defer { stream.close() }
                var buffer = [UInt8](repeating:0,count:4096)
                while true { let count = stream.read(&buffer,maxLength:buffer.count); if count <= 0 { break }; bytes.append(buffer,count:count) }
            }
            let fields = try! JSONSerialization.jsonObject(with:bytes) as! [String:Any]
            var row = method == "POST" ? ["id":"server-id"] : Self.rows[0]
            if method == "PATCH" { precondition(request.value(forHTTPHeaderField:"If-Match") == row["etag"] as? String) }
            Self.writes += 1
            row.merge(fields) { _,new in new }; row["etag"] = String(Self.writes)
            Self.rows = [row]; reply = row
        case "DELETE": Self.rows = []; status = 204
        default: preconditionFailure(method)
        } }
        let res = HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:"HTTP/1.1",headerFields:nil)!
        client?.urlProtocol(self,didReceive:res,cacheStoragePolicy:.notAllowed)
        if status != 204 { client?.urlProtocol(self,didLoad:try! JSONSerialization.data(withJSONObject:reply)) }
        client?.urlProtocolDidFinishLoading(self)
    }
}
@main struct GoogleSyncChecks {
    @MainActor static func main() async {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [Fixture.self]
        let transport = URLSession(configuration:config)
        let store = Agenda(file:nil)
        let tokens = GoogleSession(access:"fixture",refresh:"fixture",expiry:.distantFuture,subject:"user1")
        let sync = GoogleSync(store:store,sessions:[.tasks:tokens],transport:transport)
        let today = CivilDay(2026,11,30)
        let local = AgendaItem(title:"Private",date:today)
        var shared = AgendaItem(title:"Bread",date:today); shared.uploadAccount = "user1"
        store.put(local); store.put(shared)
        await sync.sync(); await sync.sync()
        precondition(sync.message.isEmpty && Fixture.writes == 1 && store.items.count == 2)
        let index = store.items.firstIndex { $0.id == shared.id }!
        var edited = store.items[index]; edited.done = true; store.put(edited)
        Fixture.rows[0]["title"] = "Milk"; Fixture.rows[0]["etag"] = "remote"
        await sync.sync()
        precondition(sync.conflicts.isEmpty && store.items[index].title == "Milk" && store.items[index].done)
        precondition(Fixture.rows[0]["status"] as? String == "completed")
        edited = store.items[index]; edited.title = "Mac"; store.put(edited)
        Fixture.rows[0]["title"] = "Phone"; Fixture.rows[0]["etag"] = "phone"
        await sync.sync()
        precondition(sync.conflicts.count == 1 && Fixture.rows[0]["title"] as? String == "Phone")
        sync.resolve(sync.conflicts[0],local:true); await sync.sync()
        precondition(Fixture.rows[0]["title"] as? String == "Mac")
        store.remove(store.items[index])
        await sync.sync()
        precondition(store.items == [local] && Fixture.rows.isEmpty)
        let calendars = Agenda(file:nil)
        let events = GoogleSync(store:calendars,sessions:[.calendar:tokens],transport:transport)
        await events.sync(); await events.sync()
        precondition(calendars.items.count == 2)
        precondition(calendars.items.first(where:{$0.title == "Read only"})?.google?.locked == true)
        precondition(calendars.items.first(where:{$0.title == "Meeting"})?.google?.locked == false)
        print("Google Calendar fixture passed primary and shared read-only import and repeat sync.")
        print("Google Tasks API fixture passed selective upload, retry, merge, conflict resolution and deletion.")
    }
}
