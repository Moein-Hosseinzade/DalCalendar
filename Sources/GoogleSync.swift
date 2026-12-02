import Foundation
import SwiftUI

struct RemoteValues: Codable, Equatable {
    var title:String
    var day:CivilDay
    var start:Date?
    var done:Bool
    init(_ item:AgendaItem) { title = item.title; day = item.date; start = item.start; done = item.done }
    func apply(to item:inout AgendaItem) { item.title = title; item.date = day; item.start = start; item.done = done }
    // A moved event's date and start time form one field.
    func merge(local:Self,remote:Self,preferLocal:Bool? = nil) -> Self? {
        var result = remote
        if local.title != title {
            if remote.title != title && remote.title != local.title && preferLocal == nil { return nil }
            if remote.title == title || preferLocal != false { result.title = local.title }
        }
        if local.start != start || local.day != day {
            if (remote.start != start || remote.day != day) && (remote.start != local.start || remote.day != local.day) && preferLocal == nil { return nil }
            if (remote.start == start && remote.day == day) || preferLocal != false { result.start = local.start; result.day = local.day }
        }
        if local.done != done { result.done = local.done }
        return result
    }
}
struct GoogleLink:Codable,Equatable {
    var service:GoogleService
    var account:String
    var calendarID:String?
    var remoteID:String
    var etag:String
    var baseline:RemoteValues
    var duration:Double?
    var span:Int?
    var locked:Bool
}
private struct RemoteRecord {
    var values:RemoteValues
    var link:GoogleLink
    var marker:UUID?
}
struct SyncConflict:Identifiable {
    var id:UUID
    var local:RemoteValues
    var remote:RemoteValues
    var link:GoogleLink
}
@MainActor final class GoogleSync:ObservableObject {
    static let shared = GoogleSync()
    @Published private(set) var connected:Set<GoogleService> = []
    @Published var busy = false
    @Published var message = ""
    @Published var conflicts:[SyncConflict] = []
    private weak var agenda:Agenda?
    private var active:[GoogleService:GoogleSession] = [:]
    private let transport: URLSession
    init(store:Agenda? = nil,sessions:[GoogleService:GoogleSession] = [:],transport:URLSession = .shared) {
        self.agenda = store; self.active = sessions; self.connected = Set(sessions.keys); self.transport = transport
    }
    private var month: CivilDay?
    private var timer:Timer?
    private var retry:Task<Void,Never>?
    private var running = false
    func start(_ store:Agenda) {
        agenda = store
        for service in GoogleService.allCases {
            if UserDefaults.standard.bool(forKey:"connected."+service.rawValue),
               let saved = try? GoogleVault.read(GoogleSession.self,key:service.rawValue) {
                active[service] = saved; connected.insert(service)
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval:180,repeats:true) { [weak self] _ in Task { @MainActor in await self?.sync() } }
        changed()
    }
    func showMonth(_ day:CivilDay) {
        let first = day.monthStart(.gregorian)
        if first != month { month = first; changed() }
    }
    func changed() {
        guard !running,!connected.isEmpty else { return }
        retry?.cancel()
        retry = Task { try? await Task.sleep(for:.seconds(2)); if !Task.isCancelled { await sync() } }
    }
    func importClient(_ data:Data) throws {
        struct File:Decodable { let installed:DesktopClient }
        let client = try JSONDecoder().decode(File.self,from:data).installed
        guard client.client_id.hasSuffix(".apps.googleusercontent.com"), !client.client_secret.isEmpty else { throw GoogleError(message:"Choose a Google Desktop OAuth client JSON file.") }
        guard connected.isEmpty else { throw GoogleError(message:"Disconnect Google before changing desktop clients.") }
        try GoogleVault.write(client,key:"client")
    }
    func connect(_ service:GoogleService) async {
        guard !busy else { return }
        busy = true
        do {
            guard let client = try GoogleVault.read(DesktopClient.self,key:"client") else { throw GoogleError(message:"Import your Google Desktop OAuth client first.") }
            let session = try await GoogleLogin().authorize(service,client:client)
            try GoogleVault.write(session,key:service.rawValue)
            active[service] = session; connected.insert(service)
            UserDefaults.standard.set(true,forKey:"connected."+service.rawValue)
            message = ""
        } catch { message = error.localizedDescription }
        busy = false
        await sync()
    }
    func disconnect(_ service:GoogleService) {
        guard !busy else { return }
        do {
            try GoogleVault.remove(service.rawValue); active.removeValue(forKey:service); connected.remove(service)
            UserDefaults.standard.removeObject(forKey:"connected."+service.rawValue)
            conflicts.removeAll { $0.link.service == service }; message = ""
        } catch { message = error.localizedDescription }
    }
    func account(_ service:GoogleService) -> String? { active[service]?.subject }
    func sync() async {
        guard let agenda,!busy,!connected.isEmpty else { return }
        busy = true; running = true
        defer { busy = false; running = false }
        var failures:[String] = []
        for service in GoogleService.allCases where connected.contains(service) {
            do { try await sync(service,agenda:agenda) } catch { failures.append(error.localizedDescription) }
        }
        message = failures.joined(separator:"\n")
    }
    private func sync(_ service:GoogleService,agenda:Agenda) async throws {
        guard var session = active[service] else { return }
        if session.expiry.timeIntervalSinceNow < 120 {
            guard let client = try GoogleVault.read(DesktopClient.self,key:"client") else { throw GoogleError(message:"Google client configuration is missing.") }
            let token = try await GoogleLogin.exchange(["client_id":client.client_id,"client_secret":client.client_secret,"refresh_token":session.refresh,"grant_type":"refresh_token"])
            session.access = token.access_token; session.expiry = Date().addingTimeInterval(token.expires_in)
            if let refresh = token.refresh_token { session.refresh = refresh }
            try GoogleVault.write(session,key:service.rawValue); active[service] = session
        }
        let records = try await fetch(service,session:session)
        for record in records {
            let owned = agenda.items.first { $0.google?.remoteID == record.link.remoteID && $0.google?.service == service && $0.google?.calendarID == record.link.calendarID && $0.google?.account == session.subject }
            let pending = record.marker.flatMap { id in agenda.items.first { $0.id == id && $0.uploadAccount == session.subject && $0.google == nil } }
            if var item = owned ?? pending {
                if item.deletionPending == true { continue }
                let base = item.google?.baseline ?? RemoteValues(item)
                guard let merged = base.merge(local:RemoteValues(item),remote:record.values) else {
                    conflicts.removeAll { $0.id == item.id }
                    conflicts.append(.init(id:item.id,local:RemoteValues(item),remote:record.values,link:record.link))
                    continue
                }
                conflicts.removeAll { $0.id == item.id }
                merged.apply(to:&item); item.google = record.link; item.uploadAccount = nil
                if agenda.items.first(where:{$0.id == item.id}) != item { agenda.put(item) }
            } else {
                var item = AgendaItem(kind:service == .tasks ? .task : .event,title:record.values.title,date:record.values.day)
                record.values.apply(to:&item); item.google = record.link; agenda.put(item)
            }
        }
        // Pending local edits are sent even when their date is outside the visible month.
        for item in agenda.items where (item.kind == .task ? GoogleService.tasks : .calendar) == service {
            guard item.rule == nil,!conflicts.contains(where:{$0.id == item.id}) else { continue }
            if let link = item.google,link.account == session.subject {
                if item.deletionPending == true {
                    _ = try await request(service,path:link.remoteID,method:"DELETE",session:session,etag:link.etag,allowMissing:true,calendarID:link.calendarID)
                    _ = agenda.commit(agenda.items.filter { $0.id != item.id })
                } else if RemoteValues(item) != link.baseline && !link.locked {
                    let result = try await request(service,path:link.remoteID,method:"PATCH",session:session,body:payload(item,create:false),etag:link.etag,calendarID:link.calendarID)
                    try accepted(result,item:item,service:service,session:session,agenda:agenda)
                }
            } else if item.google == nil && item.uploadAccount == session.subject {
                let result = try await request(service,method:"POST",session:session,body:payload(item,create:true))
                try accepted(result,item:item,service:service,session:session,agenda:agenda)
            }
        }
    }
    func resolve(_ conflict:SyncConflict,local:Bool) {
        guard let agenda,var item = agenda.items.first(where:{$0.id == conflict.id}),let baseline = item.google?.baseline,
              let value = baseline.merge(local:RemoteValues(item),remote:conflict.remote,preferLocal:local) else { return }
        value.apply(to:&item); item.google = conflict.link; agenda.put(item)
        conflicts.removeAll { $0.id == conflict.id }; changed()
    }
    private func accepted(_ raw:[String:Any],item:AgendaItem,service:GoogleService,session:GoogleSession,agenda:Agenda) throws {
        guard let record = parse(raw,service:service,account:session.subject,calendarID:item.google?.calendarID) else { throw GoogleError(message:"Google returned an unreadable item.") }
        guard var current = agenda.items.first(where:{$0.id == item.id}) else {
            var tombstone = item; tombstone.google = record.link; tombstone.uploadAccount = nil; tombstone.deletionPending = true
            agenda.put(tombstone); return
        }
        if RemoteValues(current) == RemoteValues(item) { record.values.apply(to:&current) }
        current.google = record.link; current.uploadAccount = nil; agenda.put(current)
    }
    private func fetch(_ service:GoogleService,session:GoogleSession) async throws -> [RemoteRecord] {
        var collections:[(String?,Bool)] = [(nil,false)]
        if service == .calendar {
            collections = []
            var cursor:String?
            repeat {
                var q = ["maxResults":"250"]
                q["pageToken"] = cursor
                let listing = try await request(service,session:session,query:q,listCalendars:true)
                for entry in listing["items"] as? [[String:Any]] ?? [] {
                    guard let id = entry["id"] as? String,let role = entry["accessRole"] as? String,
                          ["reader","writer","owner"].contains(role) else { continue }
                    let primary = entry["primary"] as? Bool == true
                    if primary || entry["selected"] as? Bool == true { collections.append((primary ? nil : id,role == "reader")) }
                }
                cursor = listing["nextPageToken"] as? String
            } while cursor != nil
        }
        var records:[RemoteRecord] = []
        for (id,locked) in collections {
            records += try await fetchCollection(service,session:session,calendarID:id,locked:locked)
        }
        return records
    }
    private func fetchCollection(_ service:GoogleService,session:GoogleSession,calendarID:String?,locked:Bool) async throws -> [RemoteRecord] {
        var result:[RemoteRecord] = [], token:String?
        let anchor = month ?? CivilDay(Date())
        let formatter = ISO8601DateFormatter()
        let params = service == .tasks ? ["maxResults":"100","showCompleted":"true","showHidden":"true","showDeleted":"true"] :
            ["singleEvents":"true","showDeleted":"true","maxResults":"2500","timeMin":formatter.string(from:anchor.moveMonth(-1,.gregorian).noon),"timeMax":formatter.string(from:anchor.moveMonth(2,.gregorian).noon)]
        repeat {
            var query = params; query["pageToken"] = token
            let page = try await request(service,session:session,query:query,calendarID:calendarID)
            for raw in page["items"] as? [[String:Any]] ?? [] {
                if raw["deleted"] as? Bool == true || raw["status"] as? String == "cancelled" {
                    if let agenda,let id = raw["id"] as? String, let old = agenda.items.first(where:{$0.google?.account == session.subject && $0.google?.service == service && $0.google?.remoteID == id && $0.google?.calendarID == calendarID}) {
                        if RemoteValues(old) == old.google?.baseline || old.deletionPending == true { _ = agenda.commit(agenda.items.filter { $0.id != old.id }) }
                        else { var detached = old; detached.google = nil; detached.uploadAccount = nil; agenda.put(detached) }
                    }
                } else if let record = parse(raw,service:service,account:session.subject,calendarID:calendarID,locked:locked) { result.append(record) }
            }
            token = page["nextPageToken"] as? String
        } while token != nil
        return result
    }
    private func parse(_ raw:[String:Any],service:GoogleService,account:String,calendarID:String? = nil,locked:Bool = false) -> RemoteRecord? {
        guard let id = raw["id"] as? String,let etag = raw["etag"] as? String else { return nil }
        let clock = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        func instant(_ v:Any?) -> Date? { (v as? String).flatMap { clock.date(from:$0) ?? fractional.date(from:$0) } }
        let start = raw["start"] as? [String:String] ?? [:], end = raw["end"] as? [String:String] ?? [:]
        let time = instant(start["dateTime"])
        let civil = (service == .tasks ? raw["due"] as? String : start["date"]).flatMap { CivilDay.parse(String($0.prefix(10)),kind:.gregorian) }
        guard let day = civil ?? time.map({ CivilDay($0) }) else { return nil }
        let title = raw[service == .tasks ? "title" : "summary"] as? String ?? "Untitled"
        let row = AgendaItem(kind:service == .tasks ? .task : .event,title:title,date:day,start:time,done:raw["status"] as? String == "completed")
        let values = RemoteValues(row)
        let duration = instant(end["dateTime"]).flatMap { finish in time.map { finish.timeIntervalSince($0) } }
        let span = end["date"].flatMap { CivilDay.parse($0,kind:.gregorian) }.map { Int($0.noon.timeIntervalSince(day.noon)/86400) }
        let marker = service == .tasks ? (raw["notes"] as? String)?.components(separatedBy:"DalCalendar-ID: ").last :
            ((raw["extendedProperties"] as? [String:Any])?["private"] as? [String:String])?["dalID"]
        return .init(values:values,link:.init(service:service,account:account,calendarID:calendarID,remoteID:id,etag:etag,baseline:values,duration:duration,span:span,locked:locked || (raw["locked"] as? Bool ?? false)),marker:marker.flatMap(UUID.init(uuidString:)))
    }
    private func payload(_ item:AgendaItem,create:Bool) -> [String:Any] {
        let clock = ISO8601DateFormatter()
        if item.kind == .task {
            var data:[String:Any] = ["title":item.title,"due":item.date.iso+"T00:00:00Z","status":item.done ? "completed" : "needsAction"]
            if create { data["notes"] = "DalCalendar-ID: "+item.id.uuidString }
            return data
        }
        var data:[String:Any] = ["summary":item.title]
        if create {
            data["id"] = item.id.uuidString.lowercased().replacingOccurrences(of:"-",with:"")
            data["extendedProperties"] = ["private":["dalID":item.id.uuidString]]
        }
        if let time = item.start {
            data["start"] = ["dateTime":clock.string(from:time)]
            data["end"] = ["dateTime":clock.string(from:time.addingTimeInterval(item.google?.duration ?? 3600))]
        } else {
            data["start"] = ["date":item.date.iso]; data["end"] = ["date":item.date.adding(item.google?.span ?? 1).iso]
        }
        return data
    }
    private func request(_ service:GoogleService,path:String? = nil,method:String = "GET",session:GoogleSession,
                         query:[String:String] = [:],body:[String:Any]? = nil,etag:String? = nil,allowMissing:Bool = false,calendarID:String? = nil,listCalendars:Bool = false) async throws -> [String:Any] {
        let base = service == .tasks ? "https://tasks.googleapis.com/tasks/v1/lists/@default/tasks" : "https://www.googleapis.com/calendar/v3/calendars/primary/events"
        let url:URL
        if listCalendars { url = URL(string:"https://www.googleapis.com/calendar/v3/users/me/calendarList")! }
        else if let calendarID, service == .calendar {
            url = URL(string:"https://www.googleapis.com/calendar/v3/calendars")!.appendingPathComponent(calendarID).appendingPathComponent("events")
        } else { url = URL(string:base)! }
        var components = URLComponents(url:path.map { url.appendingPathComponent($0) } ?? url,resolvingAgainstBaseURL:false)!
        components.queryItems = query.isEmpty ? nil : query.map(URLQueryItem.init)
        var req = URLRequest(url:components.url!); req.httpMethod = method
        req.setValue("Bearer "+session.access,forHTTPHeaderField:"Authorization")
        if let etag { req.setValue(etag,forHTTPHeaderField:"If-Match") }
        if let body { req.setValue("application/json",forHTTPHeaderField:"Content-Type"); req.httpBody = try JSONSerialization.data(withJSONObject:body) }
        let (data,res) = try await transport.data(for:req)
        let status = (res as? HTTPURLResponse)?.statusCode ?? 0
        if allowMissing && [404,410].contains(status) { return [:] }
        guard (200..<300).contains(status) else { throw GoogleError(message:"Google \(service.rawValue) returned \(status). Local changes are saved for retry.") }
        return data.isEmpty ? [:] : (try JSONSerialization.jsonObject(with:data) as? [String:Any] ?? [:])
    }
}

struct GooglePreferences: View {
    @ObservedObject var opt: Options
    @ObservedObject private var sync = GoogleSync.shared
    @AppStorage("defaultGoogleTasks") var taskDefault = false
    @AppStorage("defaultGoogleCalendar") var eventDefault = false
    var body: some View {
        SettingsGroup("Google") {
            LabeledContent(opt.t("برنامهٔ OAuth دسکتاپ","Desktop OAuth client")) {
                Button(opt.t("انتخاب JSON…","Choose JSON…")) {
                    let picker = NSOpenPanel(); picker.allowedContentTypes = [.json]
                    if picker.runModal() == .OK,let url = picker.url {
                        do { try sync.importClient(Data(contentsOf:url)); sync.message = opt.t("پیکربندی ذخیره شد","Client configuration saved.") }
                        catch { sync.message = error.localizedDescription }
                    }
                }
            }
            ForEach(GoogleService.allCases,id:\.self) { service in
                let linked = sync.connected.contains(service)
                LabeledContent(service == .tasks ? "Google Tasks" : "Google Calendar") {
                    Button(linked ? opt.t("قطع اتصال","Disconnect") : opt.t("اتصال…","Connect…")) {
                        if linked { sync.disconnect(service) }
                        else { Task { await sync.connect(service) } }
                    }.disabled(sync.busy)
                }
            }
            if sync.connected.contains(.tasks) { Toggle(opt.t("کارهای جدید در گوگل","Save new tasks to Google by default"),isOn:$taskDefault) }
            if sync.connected.contains(.calendar) { Toggle(opt.t("رویدادهای جدید در گوگل","Save new events to Google by default"),isOn:$eventDefault) }
            if !sync.connected.isEmpty {
                Button(sync.busy ? opt.t("در حال همگام‌سازی…","Syncing…") : opt.t("همگام‌سازی","Sync Now")) { Task { await sync.sync() } }.disabled(sync.busy)
            }
            if !sync.message.isEmpty { Text(sync.message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
        }
        if !sync.conflicts.isEmpty {
            SettingsGroup(opt.t("تعارض‌های همگام‌سازی","Sync conflicts")) {
                ForEach(sync.conflicts) { conflict in
                    VStack(alignment:.leading) {
                        ForEach([true,false],id:\.self) { local in
                            let value = local ? conflict.local : conflict.remote
                            Button {
                                sync.resolve(conflict,local:local)
                            } label:{
                                Text((local ? "Mac" : "Google") + " · " + value.title + " · " + (value.start?.formatted() ?? value.day.iso))
                            }
                        }
                    }
                }
            }
        }
    }
}
