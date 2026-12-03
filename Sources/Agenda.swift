import SwiftUI

enum ItemKind: String, Codable { case task, event }
struct AgendaItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: ItemKind = .task
    var title = ""
    var date: CivilDay
    // Civil-day items keep their date when the display time zone changes.
    var start: Date?
    var done = false
    var apple: AppleLink?
    var rule: RepeatRule?
    var occurrenceDay: CivilDay?
    // Minutes past midnight for civil dates, or minutes before a timed event.
    var reminderMinutes: Int?
    var rowID: String { id.uuidString + (occurrenceDay?.iso ?? "") }
    func displayedDay(_ zone: TimeZone) -> CivilDay { start.map { CivilDay($0,zone:zone) } ?? date }
}
@MainActor final class Agenda: ObservableObject {
    @Published private(set) var items: [AgendaItem] = []
    @Published private(set) var externalItems: [AgendaItem] = []
    @Published var problem: String?
    var defaultSkip = UserDefaults.standard.bool(forKey:"skipMissing")
    var didSave: (() -> Void)?
    var onExternalToggleDone: ((AgendaItem) -> Void)?
    var onExternalEdit: ((AgendaItem, EditRange, Bool) -> Void)?
    private var writable = true
    private let file: URL?
    init(file: URL?, migratingFrom legacyFile: URL? = nil) {
        self.file = file
        guard let file else { return }
        do {
            let data = try legacyFile.map { try Self.loadOrMigrate(to:file,from:$0) } ?? Data(contentsOf:file)
            items = try JSONDecoder().decode([AgendaItem].self,from:data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile && legacyFile == nil {
            // A fresh store with no existing agenda starts empty.
        } catch {
            writable = false
            problem = error.localizedDescription
        }
    }

    private static func loadOrMigrate(to file: URL, from legacy: URL) throws -> Data {
        do { return try Data(contentsOf:file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { }

        let data: Data
        do { data = try Data(contentsOf:legacy) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // Recheck the destination in case another launch just created it.
            do { return try Data(contentsOf:file) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile { return Data("[]".utf8) }
        }

        // Leave an unreadable old agenda untouched and surface the existing load error.
        _ = try JSONDecoder().decode([AgendaItem].self,from:data)
        let manager = FileManager.default
        let folder = file.deletingLastPathComponent()
        try manager.createDirectory(at:folder,withIntermediateDirectories:true)
        let staging = folder.appendingPathComponent(".agenda-migration-\(UUID().uuidString)")
        try data.write(to:staging,options:.withoutOverwriting)
        defer { try? manager.removeItem(at:staging) }
        do {
            // Publish a complete copy atomically without replacing an existing agenda.
            try manager.linkItem(at:staging,to:file)
            return data
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            return try Data(contentsOf:file)
        }
    }

    func setExternalItems(_ next: [AgendaItem]) {
        guard externalItems != next else { return }
        externalItems = next
        didSave?()
    }
    func put(_ item: AgendaItem) {
        var next = items
        if let i = next.firstIndex(where: { $0.id == item.id }) { next[i] = item }
        else { next.append(item) }
        commit(next)
    }
    func remove(_ item: AgendaItem) {
        commit(items.filter { $0.id != item.id })
    }
    @discardableResult func commit(_ next: [AgendaItem]) -> Bool {
        guard writable else { problem = "The agenda could not be loaded."; return false }
        do {
            if let file {
                try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
                try JSONEncoder().encode(next).write(to:file,options:.atomic)
            }
            items = next; problem = nil; didSave?()
            return true
        } catch { problem = error.localizedDescription; return false }
    }
    private static func sortRank(_ item: AgendaItem) -> Int {
        switch item.kind {
        case .event: return item.start == nil ? 0 : 1
        case .task: return item.done ? 3 : 2
        }
    }
    func on(_ day: CivilDay, _ zone: TimeZone) -> [AgendaItem] {
        instances(day,zone).sorted { a, b in
            let ra = Self.sortRank(a), rb = Self.sortRank(b)
            if ra != rb { return ra < rb }
            if let sa = a.start, let sb = b.start, sa != sb { return sa < sb }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }
}

@MainActor final class Options: ObservableObject {
    private let defaults: UserDefaults
    @Published var language: String { didSet { save(language,"language") } }
    @Published var appearance: String { didSet { save(appearance,"appearance"); applyAppearance() } }
    @Published var persianPrimary: Bool { didSet { save(persianPrimary,"persianPrimary") } }
    @Published var menuBarDateFormat: MenuBarDateFormat { didSet { save(menuBarDateFormat.rawValue,"menuBarDateFormat") } }
    @Published var menuBarAgendaIndicator: MenuBarAgendaIndicator { didSet { save(menuBarAgendaIndicator.rawValue,"menuBarAgendaIndicator") } }
    @Published var countdownColor: CountdownColor { didSet { save(countdownColor.rawValue,"countdownColor") } }
    @Published var darkCountdownCard: Bool { didSet { save(darkCountdownCard,"darkCountdownCard") } }
    @Published var darkMonthGrid: Bool { didSet { save(darkMonthGrid,"darkMonthGrid") } }
    @Published var keepPopupOpen: Bool { didSet { save(keepPopupOpen,"keepPopupOpen") } }
    @Published var secondary: Bool { didSet { save(secondary,"secondary") } }
    @Published var tehran: Bool { didSet { save(tehran,"tehran") } }
    @Published var names: Bool { didSet { save(names,"names") } }
    @Published var religious: Bool { didSet { save(religious,"religious") } }
    @Published var cultural: Bool { didSet { save(cultural,"cultural") } }
    @Published var followRegion: Bool { didSet { save(followRegion,"followRegion") } }
    @Published var us: Bool { didSet { save(us,"us") } }
    @Published var ca: Bool { didSet { save(ca,"ca") } }
    var regions: Set<String> {
        var result = Set<String>()
        if followRegion, let region = Locale.autoupdatingCurrent.region?.identifier { result.insert(region) }
        if us { result.insert("US") }
        if ca { result.insert("CA") }
        return result
    }
    let checkpoint: Bool
    init(checkpoint: Bool) {
        self.checkpoint = checkpoint
        let d = checkpoint ? UserDefaults(suiteName:"local.jey.PersianCalendar.preview")! : .standard
        defaults = d
        followRegion = d.object(forKey:"followRegion") as? Bool ?? true
        us = checkpoint || d.bool(forKey:"us"); ca = checkpoint || d.bool(forKey:"ca")
        language = checkpoint ? "fa" : d.string(forKey:"language") ?? "system"
        appearance = checkpoint ? "light" : d.string(forKey:"appearance") ?? "system"
        persianPrimary = checkpoint || (d.object(forKey:"persianPrimary") as? Bool ?? true)
        menuBarDateFormat = checkpoint ? .day : d.string(forKey:"menuBarDateFormat").flatMap(MenuBarDateFormat.init(rawValue:)) ?? .day
        menuBarAgendaIndicator = checkpoint ? .doubleDot : d.string(forKey:"menuBarAgendaIndicator").flatMap(MenuBarAgendaIndicator.init(rawValue:)) ?? .doubleDot
        countdownColor = checkpoint ? .cobalt : d.string(forKey:"countdownColor").flatMap(CountdownColor.init(rawValue:)) ?? .cobalt
        darkCountdownCard = !checkpoint && d.bool(forKey:"darkCountdownCard")
        darkMonthGrid = !checkpoint && d.bool(forKey:"darkMonthGrid")
        keepPopupOpen = checkpoint || (d.object(forKey:"keepPopupOpen") as? Bool ?? true)
        secondary = checkpoint || (d.object(forKey:"secondary") as? Bool ?? true)
        tehran = d.bool(forKey:"tehran")
        names = d.object(forKey:"names") as? Bool ?? true
        religious = d.object(forKey:"religious") as? Bool ?? true
        cultural = d.object(forKey:"cultural") as? Bool ?? true
    }
    func save(_ value: Any, _ key: String) { if !checkpoint { defaults.set(value,forKey:key) } }
    func applyAppearance() {
        NSApp.appearance = appearance == "system" ? nil : NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
    }
    var fa: Bool { language == "fa" || (language == "system" && (Locale.preferredLanguages.first ?? "").hasPrefix("fa")) }
    func t(_ faText: String, _ en: String) -> String { fa ? faText : en }
    var zone: TimeZone { tehran ? TimeZone(identifier:"Asia/Tehran")! : .autoupdatingCurrent }
    var today: CivilDay { checkpoint ? CivilDay(2026,11,30) : CivilDay(Date(),zone:zone) }
    var primary: Calendar.Identifier { persianPrimary ? .persian : .gregorian }
    var menuBarDate: String { menuBarDateFormat.display(today,primary:primary) }
}

struct LocalBackup: Codable {
    let defaultEventCalendarID, defaultReminderListID: String?
    let skipMissing: Bool?
    let menuBarDateFormat: MenuBarDateFormat?
    let menuBarAgendaIndicator: MenuBarAgendaIndicator?
    let countdownColor: CountdownColor?
    let darkCountdownCard: Bool?
    let darkMonthGrid: Bool?
    let keepPopupOpen: Bool?
    let version: Int
    let items: [AgendaItem]
    let language, appearance: String
    let persianPrimary, secondary, tehran, names, religious, cultural, followRegion, us, ca: Bool
    @MainActor init(items: [AgendaItem],options o: Options) {
        defaultEventCalendarID = UserDefaults.standard.string(forKey:"defaultAppleEventCalendarID")
        defaultReminderListID = UserDefaults.standard.string(forKey:"defaultAppleReminderListID")
        skipMissing = UserDefaults.standard.bool(forKey:"skipMissing"); version = 1; self.items = items
        language = o.language; appearance = o.appearance
        menuBarDateFormat = o.menuBarDateFormat
        menuBarAgendaIndicator = o.menuBarAgendaIndicator
        countdownColor = o.countdownColor
        darkCountdownCard = o.darkCountdownCard
        darkMonthGrid = o.darkMonthGrid
        keepPopupOpen = o.keepPopupOpen
        persianPrimary = o.persianPrimary; secondary = o.secondary; tehran = o.tehran
        names = o.names; religious = o.religious; cultural = o.cultural
        followRegion = o.followRegion; us = o.us; ca = o.ca
    }
    func validate() throws {
        guard version == 1, Set(items.map(\.id)).count == items.count,
              ["system","fa","en"].contains(language), ["system","dark","light"].contains(appearance)
        else { throw CocoaError(.fileReadCorruptFile) }
        for item in items {
            let d = item.date
            guard (1...9999).contains(d.year),(1...12).contains(d.month),(1...31).contains(d.day),
                  CivilDay(d.noon) == d, !item.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
            else { throw CocoaError(.fileReadCorruptFile) }
        }
    }
    @MainActor func apply(to o: Options) {
        if !o.checkpoint {
            if let defaultEventCalendarID { UserDefaults.standard.set(defaultEventCalendarID,forKey:"defaultAppleEventCalendarID") }
            if let defaultReminderListID { UserDefaults.standard.set(defaultReminderListID,forKey:"defaultAppleReminderListID") }
        }
        o.language = language; o.appearance = appearance; o.persianPrimary = persianPrimary
        if let menuBarDateFormat { o.menuBarDateFormat = menuBarDateFormat }
        if let menuBarAgendaIndicator { o.menuBarAgendaIndicator = menuBarAgendaIndicator }
        if let countdownColor { o.countdownColor = countdownColor }
        if let darkCountdownCard { o.darkCountdownCard = darkCountdownCard }
        if let darkMonthGrid { o.darkMonthGrid = darkMonthGrid }
        if let keepPopupOpen { o.keepPopupOpen = keepPopupOpen }
        o.secondary = secondary; o.tehran = tehran; o.names = names; o.religious = religious
        o.cultural = cultural; o.followRegion = followRegion; o.us = us; o.ca = ca
    }
}
