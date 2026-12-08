import Darwin
import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

enum WidgetConstants {
    static let appGroupID = "group.local.jey.PersianCalendar"
    static let mutationNotification = Notification.Name("local.jey.PersianCalendar.widgetMutation")
    static let urlScheme = "dalcalendar"
}

enum WidgetItemKind: String, Codable, Equatable, Sendable {
    case task
    case event
}

struct WidgetAgendaItem: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var rowID: String
    var kind: WidgetItemKind
    var title: String
    var day: CivilDay
    var occurrenceDay: CivilDay?
    var start: Date?
    var duration: Double?
    var done: Bool
    var colorHex: UInt32?
    var sourceLabel: String
    var isApple: Bool

    var accentColor: Color {
        if let hex = colorHex {
            return Color(
                .sRGB,
                red: Double((hex >> 16) & 0xFF) / 255.0,
                green: Double((hex >> 8) & 0xFF) / 255.0,
                blue: Double(hex & 0xFF) / 255.0
            )
        }
        return kind == .event
            ? Color(.sRGB, red: 0.0, green: 0.53, blue: 1.0)
            : Color(.sRGB, red: 0.96, green: 0.62, blue: 0.04)
    }
}

struct WidgetWeatherData: Codable, Equatable, Sendable {
    var temperatureCelsius: Double
    var conditionRaw: String
    var cityFa: String
    var cityEn: String
    var useFahrenheit: Bool
    var fetchedAt: Date

    func cityName(persian: Bool) -> String {
        persian && !cityFa.isEmpty ? cityFa : cityEn
    }

    func shortTemperature(persian: Bool) -> String {
        let converted = useFahrenheit ? (temperatureCelsius * 9.0 / 5.0 + 32.0) : temperatureCelsius
        let rounded = Int(converted.rounded())
        let absVal = abs(rounded)
        let numStr = persian ? digits(absVal) : String(absVal)
        let sign = rounded < 0 ? (persian ? "−" : "-") : ""
        return sign + numStr + "°"
    }

    var symbolName: String {
        switch conditionRaw {
        case "clearDay": "sun.max.fill"
        case "clearNight": "moon.stars.fill"
        case "cloudy": "cloud.fill"
        case "rain": "cloud.rain.fill"
        case "snow": "snowflake"
        case "wind": "wind"
        default: "sun.max.fill"
        }
    }

    func conditionTitle(persian: Bool) -> String {
        switch conditionRaw {
        case "clearDay": persian ? "آفتابی" : "Clear"
        case "clearNight": persian ? "شب صاف" : "Clear night"
        case "cloudy": persian ? "ابری" : "Cloudy"
        case "rain": persian ? "بارانی" : "Rain"
        case "snow": persian ? "برفی" : "Snow"
        case "wind": persian ? "بادی" : "Windy"
        default: persian ? "آفتابی" : "Clear"
        }
    }
}

struct WidgetSnapshot: Codable, Equatable, Sendable {
    var version: Int = 1
    var generatedAt: Date
    var fa: Bool
    var persianPrimary: Bool
    var secondary: Bool
    var timeZoneID: String
    var countdownColor: CountdownColor
    var darkCountdownCard: Bool
    var darkMonthGrid: Bool
    var showOccasionNames: Bool
    var showReligious: Bool
    var showCultural: Bool
    var showProfessions: Bool
    var showInternational: Bool
    var regions: [String]
    var weatherEnabled: Bool
    var weather: WidgetWeatherData?
    var items: [WidgetAgendaItem]
    var overdue: [WidgetAgendaItem]

    var primaryCalendar: Calendar.Identifier { persianPrimary ? .persian : .gregorian }

    var timeZone: TimeZone {
        if timeZoneID != "system", let tz = TimeZone(identifier: timeZoneID) {
            return tz
        }
        return .autoupdatingCurrent
    }

    var regionSet: Set<String> { Set(regions) }

    func shows(_ occasion: Occasion) -> Bool {
        guard showOccasionNames else { return false }
        switch occasion.category {
        case .cultural: return showCultural
        case .religious: return showReligious
        case .professions: return showProfessions
        case .international: return showInternational
        }
    }

    func items(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day }
    }

    func events(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day && $0.kind == .event }
    }

    func tasks(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day && $0.kind == .task }
    }

    func hasEvent(on day: CivilDay) -> Bool {
        items.contains { $0.day == day && $0.kind == .event }
    }

    func hasUncheckedTask(on day: CivilDay) -> Bool {
        items.contains { $0.day == day && $0.kind == .task && !$0.done }
    }

    static func fallback(now: Date = Date()) -> WidgetSnapshot {
        let isFa = (Locale.preferredLanguages.first ?? "").hasPrefix("fa")
        return WidgetSnapshot(
            version: 1,
            generatedAt: now,
            fa: isFa,
            persianPrimary: true,
            secondary: true,
            timeZoneID: "system",
            countdownColor: .cobalt,
            darkCountdownCard: false,
            darkMonthGrid: false,
            showOccasionNames: true,
            showReligious: true,
            showCultural: true,
            showProfessions: true,
            showInternational: true,
            regions: Locale.autoupdatingCurrent.region.map { [$0.identifier] } ?? [],
            weatherEnabled: false,
            weather: nil,
            items: [],
            overdue: []
        )
    }
}

struct WidgetUIState: Codable, Equatable, Sendable {
    var dayISO: String = ""
    var monthOffset: Int = 0
    var agendaPage: Int = 0

    mutating func normalize(for today: CivilDay) {
        if dayISO != today.iso {
            dayISO = today.iso
            monthOffset = 0
            agendaPage = 0
        }
    }
}

struct WidgetPendingAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case toggleTask
    }
    var kind: Kind
    var itemID: UUID
    var occurrenceDay: CivilDay?
    var rowID: String
    var createdAt: Date
}

enum WidgetSharedStore {
    private static func realUserHomeURL() -> URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func containerURL(override: URL? = nil) -> URL {
        if let override { return override }
        return realUserHomeURL()
            .appendingPathComponent("Library/Application Support/local.jey.DalCalendar", isDirectory: true)
    }

    private static func snapshotURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-snapshot.json")
    }

    private static func uiStateURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-ui-state.json")
    }

    private static func actionsURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-actions.json")
    }

    static func loadSnapshot(base: URL? = nil) -> WidgetSnapshot {
        let url = snapshotURL(base: base)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .fallback()
        }
        return decoded
    }

    @discardableResult
    static func saveSnapshot(_ snapshot: WidgetSnapshot, base: URL? = nil) -> Bool {
        let url = snapshotURL(base: base)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func loadUIState(for today: CivilDay, base: URL? = nil) -> WidgetUIState {
        let url = uiStateURL(base: base)
        var state: WidgetUIState
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(WidgetUIState.self, from: data) {
            state = decoded
        } else {
            state = WidgetUIState()
        }
        state.normalize(for: today)
        return state
    }

    @discardableResult
    static func saveUIState(_ state: WidgetUIState, base: URL? = nil) -> Bool {
        let url = uiStateURL(base: base)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func loadPendingActions(base: URL? = nil) -> [WidgetPendingAction] {
        let url = actionsURL(base: base)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([WidgetPendingAction].self, from: data) else {
            return []
        }
        return decoded
    }

    static func appendPendingAction(_ action: WidgetPendingAction, base: URL? = nil) {
        var existing = loadPendingActions(base: base)
        existing.append(action)
        let url = actionsURL(base: base)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(existing) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func drainPendingActions(base: URL? = nil) -> [WidgetPendingAction] {
        let pending = loadPendingActions(base: base)
        guard !pending.isEmpty else { return [] }
        let url = actionsURL(base: base)
        try? FileManager.default.removeItem(at: url)
        return pending
    }

    /// Optimistically flips a task in widget-snapshot.json so the widget updates immediately,
    /// queues a pending action for the host app, and broadcasts a distributed notification.
    @discardableResult
    static func toggleTaskOptimistically(itemID: UUID, occurrenceDay: CivilDay?, rowID: String, base: URL? = nil) -> Bool {
        var snapshot = loadSnapshot(base: base)
        var changed = false
        for i in snapshot.items.indices {
            if snapshot.items[i].rowID == rowID || (snapshot.items[i].id == itemID && snapshot.items[i].occurrenceDay == occurrenceDay) {
                snapshot.items[i].done.toggle()
                changed = true
            }
        }
        for i in snapshot.overdue.indices {
            if snapshot.overdue[i].rowID == rowID || (snapshot.overdue[i].id == itemID && snapshot.overdue[i].occurrenceDay == occurrenceDay) {
                snapshot.overdue[i].done.toggle()
                changed = true
            }
        }
        if changed {
            snapshot.overdue.removeAll { $0.done }
            _ = saveSnapshot(snapshot, base: base)
        }
        appendPendingAction(
            WidgetPendingAction(
                kind: .toggleTask,
                itemID: itemID,
                occurrenceDay: occurrenceDay,
                rowID: rowID,
                createdAt: Date()
            ),
            base: base
        )
        DistributedNotificationCenter.default().post(name: WidgetConstants.mutationNotification, object: nil)
        return changed
    }

    static func stepMonthOffset(by delta: Int, today: CivilDay, base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        ui.monthOffset = max(-12, min(12, ui.monthOffset + delta))
        _ = saveUIState(ui, base: base)
    }

    static func resetMonthOffset(today: CivilDay, base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        ui.monthOffset = 0
        _ = saveUIState(ui, base: base)
    }

    static func stepAgendaPage(by delta: Int, pageCount: Int, today: CivilDay, base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        let total = max(1, pageCount)
        ui.agendaPage = (ui.agendaPage + delta + total * 10) % total
        _ = saveUIState(ui, base: base)
    }

    static func reloadAllWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

enum WidgetDeepLink: Equatable {
    case today
    case day(CivilDay)
    case newItem(WidgetItemKind, CivilDay?)
    case convert(CivilDay?)

    var url: URL {
        switch self {
        case .today:
            return URL(string: "\(WidgetConstants.urlScheme)://today")!
        case .day(let day):
            return URL(string: "\(WidgetConstants.urlScheme)://day/\(day.iso)")!
        case .newItem(let kind, let day):
            if let day {
                return URL(string: "\(WidgetConstants.urlScheme)://new?kind=\(kind.rawValue)&day=\(day.iso)")!
            }
            return URL(string: "\(WidgetConstants.urlScheme)://new?kind=\(kind.rawValue)")!
        case .convert(let day):
            if let day {
                return URL(string: "\(WidgetConstants.urlScheme)://convert?day=\(day.iso)")!
            }
            return URL(string: "\(WidgetConstants.urlScheme)://convert")!
        }
    }

    static func parse(_ url: URL) -> WidgetDeepLink? {
        guard url.scheme?.lowercased() == WidgetConstants.urlScheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).compactMap { item in
            item.value.map { (item.name.lowercased(), $0) }
        })
        func parseISO(_ raw: String?) -> CivilDay? {
            guard let raw else { return nil }
            let parts = raw.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            let day = CivilDay(parts[0], parts[1], parts[2])
            return CivilDay(day.noon) == day ? day : nil
        }

        switch host {
        case "today":
            return .today
        case "day":
            let slug = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if let day = parseISO(slug) ?? parseISO(query["day"]) {
                return .day(day)
            }
            return .today
        case "new":
            let kind = query["kind"] == "event" ? WidgetItemKind.event : WidgetItemKind.task
            return .newItem(kind, parseISO(query["day"]))
        case "convert":
            return .convert(parseISO(query["day"]))
        default:
            return .today
        }
    }
}

#if !DAL_WIDGET_EXTENSION
@MainActor
enum WidgetSnapshotSync {
    static func build(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?,
        now: Date = Date()
    ) -> WidgetSnapshot {
        let zone = options.zone
        let today = options.today
        let startDay = today.adding(-35)
        let endDay = today.adding(70)
        let fa = options.fa

        var collected: [WidgetAgendaItem] = []
        var cursor = startDay
        while cursor <= endDay {
            let dayItems = agenda.on(cursor, zone)
            for item in dayItems {
                let source: String
                if let apple = item.apple {
                    source = apple.calendarTitle.isEmpty ? (fa ? "مک" : "Apple") : apple.calendarTitle
                } else {
                    source = fa ? "محلی" : "Local"
                }
                collected.append(
                    WidgetAgendaItem(
                        id: item.id,
                        rowID: item.rowID,
                        kind: item.kind == .event ? .event : .task,
                        title: item.title,
                        day: cursor,
                        occurrenceDay: item.occurrenceDay,
                        start: item.start,
                        duration: item.apple?.duration,
                        done: item.done,
                        colorHex: item.apple?.colorHex,
                        sourceLabel: source,
                        isApple: item.apple != nil
                    )
                )
            }
            cursor = cursor.adding(1)
        }

        let overdueItems = agenda.overdue(before: today, zone: zone).map { item -> WidgetAgendaItem in
            let source: String
            if let apple = item.apple {
                source = apple.calendarTitle.isEmpty ? (fa ? "یادآور" : "Reminders") : apple.calendarTitle
            } else {
                source = fa ? "محلی" : "Local"
            }
            return WidgetAgendaItem(
                id: item.id,
                rowID: item.rowID,
                kind: .task,
                title: item.title,
                day: item.date,
                occurrenceDay: item.occurrenceDay,
                start: item.start,
                duration: item.apple?.duration,
                done: item.done,
                colorHex: item.apple?.colorHex,
                sourceLabel: source,
                isApple: item.apple != nil
            )
        }

        let weatherData: WidgetWeatherData?
        if options.weatherEnabled, let ws = weatherSnapshot {
            weatherData = WidgetWeatherData(
                temperatureCelsius: ws.temperatureCelsius,
                conditionRaw: ws.condition.rawValue,
                cityFa: options.weatherCity.fa,
                cityEn: options.weatherCity.en,
                useFahrenheit: options.weatherUnit == .fahrenheit,
                fetchedAt: ws.fetchedAt
            )
        } else {
            weatherData = nil
        }

        return WidgetSnapshot(
            version: 1,
            generatedAt: now,
            fa: fa,
            persianPrimary: options.persianPrimary,
            secondary: options.secondary,
            timeZoneID: options.timeZoneID,
            countdownColor: options.countdownColor,
            darkCountdownCard: options.darkCountdownCard,
            darkMonthGrid: options.darkMonthGrid,
            showOccasionNames: options.names,
            showReligious: options.religious,
            showCultural: options.cultural,
            showProfessions: options.professions,
            showInternational: options.international,
            regions: Array(options.regions).sorted(),
            weatherEnabled: options.weatherEnabled,
            weather: weatherData,
            items: collected,
            overdue: overdueItems
        )
    }

    static func publish(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?,
        base: URL? = nil,
        reload: Bool = true
    ) {
        guard !options.checkpoint else { return }
        let snapshot = build(options: options, agenda: agenda, weatherSnapshot: weatherSnapshot)
        if WidgetSharedStore.saveSnapshot(snapshot, base: base), reload {
            WidgetSharedStore.reloadAllWidgets()
        }
    }

    @discardableResult
    static func applyPendingActions(to agenda: Agenda, options: Options, base: URL? = nil) -> Int {
        let actions = WidgetSharedStore.drainPendingActions(base: base)
        guard !actions.isEmpty else { return 0 }
        let zone = options.zone
        var applied = 0

        for action in actions {
            switch action.kind {
            case .toggleTask:
                if let target = findItem(for: action, in: agenda, zone: zone, today: options.today) {
                    agenda.toggleDone(target)
                    applied += 1
                }
            }
        }
        return applied
    }

    private static func findItem(
        for action: WidgetPendingAction,
        in agenda: Agenda,
        zone: TimeZone,
        today: CivilDay
    ) -> AgendaItem? {
        if let day = action.occurrenceDay {
            if let match = agenda.instances(day, zone).first(where: { $0.id == action.itemID || $0.rowID == action.rowID }) {
                return match
            }
        }
        if let local = agenda.items.first(where: { $0.id == action.itemID }) {
            if let day = action.occurrenceDay, let occ = local.occurrence(on: day, defaultSkip: agenda.defaultSkip) {
                return occ
            }
            return local
        }
        if let external = agenda.externalItems.first(where: { $0.id == action.itemID || $0.rowID == action.rowID }) {
            return external
        }
        return agenda.overdue(before: today, zone: zone).first { $0.id == action.itemID || $0.rowID == action.rowID }
    }
}
#endif
