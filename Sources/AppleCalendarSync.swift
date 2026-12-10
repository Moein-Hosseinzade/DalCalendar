import AppKit
import CryptoKit
import EventKit
import SwiftUI

struct AppleLink: Codable, Equatable {
    var kind: ItemKind
    var identifier: String
    var occurrenceStart: Date?
    var calendarID: String
    var calendarTitle: String
    var sourceTitle: String
    var locked: Bool
    var duration: Double?
    var span: Int?
    var colorHex: UInt32?
    var recurring: Bool
    var hasCustomRecurrence: Bool = false
    var customRecurrenceEn: String? = nil
    var customRecurrenceFa: String? = nil

    var displayName: String {
        let source = sourceTitle.trimmingCharacters(in:.whitespacesAndNewlines)
        if source.isEmpty || source.caseInsensitiveCompare(calendarTitle) == .orderedSame {
            return calendarTitle
        }
        return "\(calendarTitle) (\(source))"
    }

    var color: Color? {
        colorHex.map(Self.swiftUIColor(hex:))
    }

    static func swiftUIColor(hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

struct AppleCalendarInfo: Identifiable, Equatable {
    var id: String
    var title: String
    var sourceTitle: String
    var kind: ItemKind
    var writable: Bool
    var colorHex: UInt32?

    var displayName: String {
        let source = sourceTitle.trimmingCharacters(in:.whitespacesAndNewlines)
        if source.isEmpty || source.caseInsensitiveCompare(title) == .orderedSame {
            return title
        }
        return "\(title) (\(source))"
    }

    var color: Color {
        colorHex.map(AppleLink.swiftUIColor(hex:)) ?? .blue
    }

    static func menuColorDot(_ hex: UInt32?) -> NSImage {
        let fill: NSColor
        if let hex {
            fill = NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1
            )
        } else {
            fill = NSColor.systemGray
        }
        let image = NSImage(size:NSSize(width:12,height:10),flipped:false) { _ in
            fill.setFill()
            NSBezierPath(ovalIn:NSRect(x:0,y:1,width:8,height:8)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}

struct AppleCalendarGroup: Identifiable, Equatable {
    var id: String { sourceTitle }
    var sourceTitle: String
    var calendars: [AppleCalendarInfo]
}

enum AppleCalendarAccess: Equatable {
    case notDetermined, authorized, denied
}

struct AppleSyncError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
protocol AppleStoreBackend: AnyObject {
    func access(for kind: ItemKind) -> AppleCalendarAccess
    func requestAccess(for kind: ItemKind) async throws -> Bool
    func calendars(for kind: ItemKind) -> [AppleCalendarInfo]
    func fetchEvents(calendarIDs: Set<String>, ranges: [(Date, Date)]) -> [AgendaItem]
    func fetchReminders(calendarIDs: Set<String>) async -> [AgendaItem]
    func createItem(_ item: AgendaItem, calendarID: String) throws
    func updateItem(_ item: AgendaItem, future: Bool, updateRecurrence: Bool) throws
    func deleteItem(_ item: AgendaItem, future: Bool) throws
    func toggleReminder(_ item: AgendaItem) throws
    func observeChanges(_ handler: @escaping @MainActor () -> Void) -> AnyObject?
}

@MainActor
final class LiveEventKitBackend: AppleStoreBackend {
    private let store = EKEventStore()

    func access(for kind: ItemKind) -> AppleCalendarAccess {
        let status = EKEventStore.authorizationStatus(for: kind == .event ? .event : .reminder)
        switch status {
        case .fullAccess, .authorized: return .authorized
        case .denied, .restricted: return .denied
        case .notDetermined, .writeOnly: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    func requestAccess(for kind: ItemKind) async throws -> Bool {
        if kind == .event {
            return try await store.requestFullAccessToEvents()
        } else {
            return try await store.requestFullAccessToReminders()
        }
    }

    func calendars(for kind: ItemKind) -> [AppleCalendarInfo] {
        let type: EKEntityType = kind == .event ? .event : .reminder
        return store.calendars(for:type).map { cal in
            AppleCalendarInfo(
                id: cal.calendarIdentifier,
                title: cal.title,
                sourceTitle: cal.source?.title ?? "",
                kind: kind,
                writable: cal.allowsContentModifications,
                colorHex: Self.hexColor(cal.cgColor)
            )
        }.sorted {
            ($0.sourceTitle.localizedCaseInsensitiveCompare($1.sourceTitle) == .orderedSame
                ? $0.title.localizedCaseInsensitiveCompare($1.title)
                : $0.sourceTitle.localizedCaseInsensitiveCompare($1.sourceTitle)) == .orderedAscending
        }
    }

    func fetchEvents(calendarIDs: Set<String>, ranges: [(Date, Date)]) -> [AgendaItem] {
        guard !calendarIDs.isEmpty else { return [] }
        let selected = store.calendars(for:.event).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !selected.isEmpty else { return [] }
        var seen = Set<String>()
        var result: [AgendaItem] = []
        for (start, end) in ranges {
            let predicate = store.predicateForEvents(withStart:start,end:end,calendars:selected)
            for event in store.events(matching:predicate) {
                guard let id = event.eventIdentifier else { continue }
                let key = id + "|" + String(Int(event.startDate.timeIntervalSinceReferenceDate))
                guard seen.insert(key).inserted else { continue }
                result.append(Self.agendaItem(from:event))
            }
        }
        return result
    }

    func fetchReminders(calendarIDs: Set<String>) async -> [AgendaItem] {
        guard !calendarIDs.isEmpty else { return [] }
        let selected = store.calendars(for:.reminder).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !selected.isEmpty else { return [] }
        let predicate = store.predicateForReminders(in:selected)
        let reminders: [EKReminder] = await withCheckedContinuation { continuation in
            store.fetchReminders(matching:predicate) { list in
                continuation.resume(returning:list ?? [])
            }
        }
        return reminders.compactMap(Self.agendaItem(from:))
    }

    func createItem(_ item: AgendaItem, calendarID: String) throws {
        guard let calendar = store.calendar(withIdentifier:calendarID), calendar.allowsContentModifications else {
            throw AppleSyncError(message:"Selected calendar is unavailable or read-only.")
        }
        if item.kind == .event {
            let event = EKEvent(eventStore:store)
            event.calendar = calendar
            Self.apply(item, to:event, duration:nil, span:nil)
            if let ekRule = Self.recurrenceRule(from:item.rule) {
                event.addRecurrenceRule(ekRule)
            }
            try store.save(event, span:.thisEvent, commit:true)
        } else {
            let reminder = EKReminder(eventStore:store)
            reminder.calendar = calendar
            Self.apply(item, to:reminder)
            if let ekRule = Self.recurrenceRule(from:item.rule) {
                reminder.addRecurrenceRule(ekRule)
            }
            try store.save(reminder, commit:true)
        }
    }

    func updateItem(_ item: AgendaItem, future: Bool, updateRecurrence: Bool) throws {
        guard let link = item.apple else { throw AppleSyncError(message:"Missing Apple calendar link.") }
        guard !link.locked else { throw AppleSyncError(message:"This calendar is read-only.") }
        if link.kind == .event {
            guard let event = locateEvent(link) else {
                throw AppleSyncError(message:"Could not find this event in macOS Calendar.")
            }
            Self.apply(item, to:event, duration:link.duration, span:link.span)
            if updateRecurrence {
                Self.replaceRecurrenceRules(on:event, with:item.rule)
            }
            let span: EKSpan = ((future || updateRecurrence) && link.recurring) ? .futureEvents : .thisEvent
            try store.save(event, span:span, commit:true)
        } else {
            guard let reminder = store.calendarItem(withIdentifier:link.identifier) as? EKReminder else {
                throw AppleSyncError(message:"Could not find this reminder in macOS Reminders.")
            }
            Self.apply(item, to:reminder)
            if updateRecurrence {
                Self.replaceRecurrenceRules(on:reminder, with:item.rule)
            }
            try store.save(reminder, commit:true)
        }
    }

    func deleteItem(_ item: AgendaItem, future: Bool) throws {
        guard let link = item.apple, !link.identifier.isEmpty, !link.calendarID.isEmpty else {
            throw AppleSyncError(message:"Missing Apple calendar link.")
        }
        guard !link.locked else { throw AppleSyncError(message:"This calendar is read-only.") }
        if link.kind == .event {
            guard let event = locateEvent(link),
                  event.calendar?.calendarIdentifier == link.calendarID,
                  event.calendar?.allowsContentModifications == true else {
                throw AppleSyncError(message:"Could not verify this event in macOS Calendar.")
            }
            let span: EKSpan = (future && link.recurring) ? .futureEvents : .thisEvent
            try store.remove(event, span:span, commit:true)
        } else {
            guard let reminder = store.calendarItem(withIdentifier:link.identifier) as? EKReminder,
                  reminder.calendar?.calendarIdentifier == link.calendarID,
                  reminder.calendar?.allowsContentModifications == true else {
                throw AppleSyncError(message:"Could not verify this reminder in macOS Reminders.")
            }
            try store.remove(reminder, commit:true)
        }
    }

    func toggleReminder(_ item: AgendaItem) throws {
        guard let link = item.apple, link.kind == .task else { return }
        guard !link.locked else { throw AppleSyncError(message:"This reminder list is read-only.") }
        guard let reminder = store.calendarItem(withIdentifier:link.identifier) as? EKReminder else {
            throw AppleSyncError(message:"Could not find this reminder in macOS Reminders.")
        }
        reminder.isCompleted.toggle()
        reminder.completionDate = reminder.isCompleted ? Date() : nil
        try store.save(reminder, commit:true)
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) -> AnyObject? {
        NotificationCenter.default.addObserver(forName:.EKEventStoreChanged,object:store,queue:.main) { _ in
            Task { @MainActor in handler() }
        }
    }

    private func locateEvent(_ link: AppleLink) -> EKEvent? {
        guard !link.identifier.isEmpty, !link.calendarID.isEmpty,
              let cal = store.calendar(withIdentifier:link.calendarID) else {
            return nil
        }
        if let start = link.occurrenceStart {
            let from = start.addingTimeInterval(-86400 * 2)
            let to = start.addingTimeInterval(86400 * 2)
            let predicate = store.predicateForEvents(withStart:from,end:to,calendars:[cal])
            let matches = store.events(matching:predicate).filter {
                $0.eventIdentifier == link.identifier && $0.calendar?.calendarIdentifier == link.calendarID
            }
            if let exact = matches.first(where:{ abs($0.startDate.timeIntervalSince(start)) < 60 }) {
                return exact
            }
            if link.recurring { return nil }
            if let first = matches.first, !first.hasRecurrenceRules { return first }
        }
        if link.recurring { return nil }
        guard let fallback = store.event(withIdentifier:link.identifier),
              fallback.calendar?.calendarIdentifier == link.calendarID,
              !fallback.hasRecurrenceRules else {
            return nil
        }
        return fallback
    }

    static func recurrenceRule(from rule: RepeatRule?) -> EKRecurrenceRule? {
        guard let rule else { return nil }
        let frequency: EKRecurrenceFrequency
        switch rule.unit {
        case .none: return nil
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        }
        let end: EKRecurrenceEnd? = rule.through.map { day in
            let cal = Calendar.current
            let endOfDay = cal.date(from:DateComponents(year:day.year,month:day.month,day:day.day,hour:23,minute:59,second:59)) ?? day.noon
            return EKRecurrenceEnd(end:endOfDay)
        }
        return EKRecurrenceRule(recurrenceWith:frequency,interval:1,end:end)
    }

    static func replaceRecurrenceRules(on item: EKCalendarItem, with rule: RepeatRule?) {
        for existing in item.recurrenceRules ?? [] {
            item.removeRecurrenceRule(existing)
        }
        if let ekRule = recurrenceRule(from:rule) {
            item.addRecurrenceRule(ekRule)
        }
    }

    static func hasCustomRecurrence(_ rules: [EKRecurrenceRule]?, startDate: Date? = nil) -> Bool {
        guard let rules, !rules.isEmpty else { return false }
        if rules.count > 1 { return true }
        let r = rules[0]
        if r.interval != 1 { return true }
        if let count = r.recurrenceEnd?.occurrenceCount, count > 0 { return true }
        if let w = r.weeksOfTheYear, !w.isEmpty { return true }
        if let y = r.daysOfTheYear, !y.isEmpty { return true }
        if let p = r.setPositions, !p.isEmpty { return true }

        let comps = startDate.map {
            Calendar(identifier:.gregorian).dateComponents([.month, .day, .weekday], from:$0)
        }
        if let dow = r.daysOfTheWeek, !dow.isEmpty {
            let matchesStartWeekday = r.frequency == .weekly
                && dow.count == 1
                && dow[0].weekNumber == 0
                && comps?.weekday == dow[0].dayOfTheWeek.rawValue
            if !matchesStartWeekday { return true }
        }
        if let dom = r.daysOfTheMonth, !dom.isEmpty {
            let matchesStartDay = (r.frequency == .monthly || r.frequency == .yearly)
                && dom.count == 1
                && comps?.day == dom[0].intValue
            if !matchesStartDay { return true }
        }
        if let moy = r.monthsOfTheYear, !moy.isEmpty {
            let matchesStartMonth = r.frequency == .yearly
                && moy.count == 1
                && comps?.month == moy[0].intValue
            if !matchesStartMonth { return true }
        }
        return false
    }

    static func customRecurrenceDescriptions(_ rules: [EKRecurrenceRule]?) -> (en: String, fa: String)? {
        guard let rules, !rules.isEmpty else { return nil }
        if rules.count > 1 {
            return ("Combined (\(rules.count) rules)", "الگوی ترکیبی (\(digits(rules.count)) شرط)")
        }
        let r = rules[0]
        let interval = max(1, r.interval)
        let cadenceEn: String
        let cadenceFa: String
        switch r.frequency {
        case .daily:
            cadenceEn = interval == 1 ? "Every day" : "Every \(interval) days"
            cadenceFa = interval == 1 ? "هر روز" : "هر \(digits(interval)) روز"
        case .weekly:
            cadenceEn = interval == 1 ? "Every week" : "Every \(interval) weeks"
            cadenceFa = interval == 1 ? "هر هفته" : "هر \(digits(interval)) هفته"
        case .monthly:
            cadenceEn = interval == 1 ? "Every month" : "Every \(interval) months"
            cadenceFa = interval == 1 ? "هر ماه" : "هر \(digits(interval)) ماه"
        case .yearly:
            cadenceEn = interval == 1 ? "Every year" : "Every \(interval) years"
            cadenceFa = interval == 1 ? "هر سال" : "هر \(digits(interval)) سال"
        @unknown default:
            cadenceEn = "Custom schedule"
            cadenceFa = "الگوی سفارشی"
        }

        var partsEn = [cadenceEn]
        var partsFa = [cadenceFa]

        if let dow = r.daysOfTheWeek, !dow.isEmpty {
            let dayNamesEn = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let dayNamesFa = ["یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"]
            let ordEn: (Int) -> String = { w in
                switch w {
                case -1: "last "
                case 1: "1st "
                case 2: "2nd "
                case 3: "3rd "
                case let n where n > 3: "\(n)th "
                default: ""
                }
            }
            let ordFa: (Int) -> String = { w in
                switch w {
                case -1: "آخرین "
                case 1: "اولین "
                case 2: "دومین "
                case 3: "سومین "
                case 4: "چهارمین "
                case 5: "پنجمین "
                default: ""
                }
            }
            let itemsEn = dow.compactMap { d -> String? in
                let idx = d.dayOfTheWeek.rawValue - 1
                guard dayNamesEn.indices.contains(idx) else { return nil }
                return ordEn(d.weekNumber) + dayNamesEn[idx]
            }
            let itemsFa = dow.compactMap { d -> String? in
                let idx = d.dayOfTheWeek.rawValue - 1
                guard dayNamesFa.indices.contains(idx) else { return nil }
                return ordFa(d.weekNumber) + dayNamesFa[idx]
            }
            if !itemsEn.isEmpty { partsEn.append("on \(itemsEn.joined(separator: ", "))") }
            if !itemsFa.isEmpty { partsFa.append(itemsFa.joined(separator: "، ")) }
        }

        if let dom = r.daysOfTheMonth, !dom.isEmpty {
            let listEn = dom.map { $0.intValue == -1 ? "last day" : "\($0.intValue)" }
            let listFa = dom.map { $0.intValue == -1 ? "آخرین روز" : digits($0.intValue) }
            partsEn.append("day \(listEn.joined(separator: ", "))")
            partsFa.append("روز \(listFa.joined(separator: "، "))")
        }

        if let moy = r.monthsOfTheYear, !moy.isEmpty {
            let enM = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
            let faM = ["ژانویه","فوریه","مارس","آوریل","مه","ژوئن","ژوئیه","اوت","سپتامبر","اکتبر","نوامبر","دسامبر"]
            let listEn = moy.compactMap { m -> String? in enM.indices.contains(m.intValue - 1) ? enM[m.intValue - 1] : nil }
            let listFa = moy.compactMap { m -> String? in faM.indices.contains(m.intValue - 1) ? faM[m.intValue - 1] : nil }
            if !listEn.isEmpty { partsEn.append("in \(listEn.joined(separator: ", "))") }
            if !listFa.isEmpty { partsFa.append("در \(listFa.joined(separator: "، "))") }
        }

        if let count = r.recurrenceEnd?.occurrenceCount, count > 0 {
            partsEn.append("\(count) times")
            partsFa.append("\(digits(count)) بار")
        }

        return (partsEn.joined(separator: ", "), partsFa.joined(separator: " · "))
    }

    static func repeatRule(from rules: [EKRecurrenceRule]?) -> RepeatRule? {
        guard let first = rules?.first else { return nil }
        let unit: RepeatUnit
        switch first.frequency {
        case .daily: unit = .daily
        case .weekly: unit = .weekly
        case .monthly: unit = .monthly
        case .yearly: unit = .yearly
        @unknown default: return nil
        }
        let through = first.recurrenceEnd?.endDate.map { CivilDay($0, zone:.current) }
        return RepeatRule(unit:unit,missing:.settings,persian:false,zoneID:TimeZone.current.identifier,through:through)
    }

    private static func apply(_ item: AgendaItem, to event: EKEvent, duration: Double?, span: Int?) {
        event.title = item.title
        if let start = item.start {
            event.isAllDay = false
            event.startDate = start
            event.endDate = start.addingTimeInterval(max(60, duration ?? 3600))
        } else {
            let cal = Calendar.current
            let startOfDay = cal.date(from:DateComponents(year:item.date.year,month:item.date.month,day:item.date.day)) ?? item.date.noon
            let days = max(1, span ?? 1)
            let endDay = cal.date(byAdding:.day,value:days - 1,to:startOfDay) ?? startOfDay
            event.isAllDay = true
            event.startDate = startOfDay
            event.endDate = endDay
        }
    }

    private static func apply(_ item: AgendaItem, to reminder: EKReminder) {
        reminder.title = item.title
        reminder.isCompleted = item.done
        reminder.completionDate = item.done ? (reminder.completionDate ?? Date()) : nil
        var due = reminder.dueDateComponents ?? DateComponents()
        due.calendar = Calendar(identifier:.gregorian)
        due.year = item.date.year
        due.month = item.date.month
        due.day = item.date.day
        reminder.dueDateComponents = due
    }

    private static func agendaItem(from event: EKEvent) -> AgendaItem {
        let cal = event.calendar
        let day: CivilDay
        let start: Date?
        let duration: Double?
        let span: Int?
        if event.isAllDay {
            day = CivilDay(event.startDate, zone:.current)
            let endDay = CivilDay(event.endDate, zone:.current)
            start = nil
            duration = nil
            span = max(1, Int(round(endDay.noon.timeIntervalSince(day.noon) / 86400)) + 1)
        } else {
            day = CivilDay(event.startDate, zone:.current)
            start = event.startDate
            duration = max(60, event.endDate.timeIntervalSince(event.startDate))
            span = nil
        }
        let identifier = event.eventIdentifier ?? UUID().uuidString
        let isCustom = hasCustomRecurrence(event.recurrenceRules, startDate: event.startDate)
        let customDesc = isCustom ? customRecurrenceDescriptions(event.recurrenceRules) : nil
        let link = AppleLink(
            kind: .event,
            identifier: identifier,
            occurrenceStart: event.startDate,
            calendarID: cal?.calendarIdentifier ?? "",
            calendarTitle: cal?.title ?? "Calendar",
            sourceTitle: cal?.source?.title ?? "",
            locked: !(cal?.allowsContentModifications ?? false),
            duration: duration,
            span: span,
            colorHex: cal.flatMap { hexColor($0.cgColor) },
            recurring: event.hasRecurrenceRules,
            hasCustomRecurrence: isCustom,
            customRecurrenceEn: customDesc?.en,
            customRecurrenceFa: customDesc?.fa
        )
        let stableKey = "event|" + identifier + "|" + String(Int(event.startDate.timeIntervalSinceReferenceDate))
        return AgendaItem(
            id: deterministicUUID(stableKey),
            kind: .event,
            title: (event.title ?? "").isEmpty ? "Untitled" : event.title,
            date: day,
            start: start,
            done: false,
            apple: link,
            rule: repeatRule(from:event.recurrenceRules)
        )
    }

    private static func agendaItem(from reminder: EKReminder) -> AgendaItem? {
        guard let due = reminder.dueDateComponents,
              let year = due.year, let month = due.month, let day = due.day else {
            return nil
        }
        let civil = CivilDay(year, month, day)
        let cal = reminder.calendar
        let identifier = reminder.calendarItemIdentifier
        let dueDate = Calendar(identifier:.gregorian).date(from:due)
        let isCustom = hasCustomRecurrence(reminder.recurrenceRules, startDate: dueDate)
        let customDesc = isCustom ? customRecurrenceDescriptions(reminder.recurrenceRules) : nil
        let link = AppleLink(
            kind: .task,
            identifier: identifier,
            occurrenceStart: nil,
            calendarID: cal?.calendarIdentifier ?? "",
            calendarTitle: cal?.title ?? "Reminders",
            sourceTitle: cal?.source?.title ?? "",
            locked: !(cal?.allowsContentModifications ?? false),
            duration: nil,
            span: nil,
            colorHex: cal.flatMap { hexColor($0.cgColor) },
            recurring: reminder.hasRecurrenceRules,
            hasCustomRecurrence: isCustom,
            customRecurrenceEn: customDesc?.en,
            customRecurrenceFa: customDesc?.fa
        )
        return AgendaItem(
            id: deterministicUUID("reminder|" + identifier),
            kind: .task,
            title: (reminder.title ?? "").isEmpty ? "Untitled" : reminder.title,
            date: civil,
            start: nil,
            done: reminder.isCompleted,
            apple: link,
            rule: repeatRule(from:reminder.recurrenceRules)
        )
    }

    static func hexColor(_ cgColor: CGColor?) -> UInt32? {
        guard let cgColor, let rgb = NSColor(cgColor:cgColor)?.usingColorSpace(.sRGB) else { return nil }
        let r = UInt32(max(0, min(255, Int(round(rgb.redComponent * 255)))))
        let g = UInt32(max(0, min(255, Int(round(rgb.greenComponent * 255)))))
        let b = UInt32(max(0, min(255, Int(round(rgb.blueComponent * 255)))))
        return (r << 16) | (g << 8) | b
    }

    static func deterministicUUID(_ key: String) -> UUID {
        let digest = Array(SHA256.hash(data:Data(key.utf8)))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid:(
            bytes[0],bytes[1],bytes[2],bytes[3],
            bytes[4],bytes[5],bytes[6],bytes[7],
            bytes[8],bytes[9],bytes[10],bytes[11],
            bytes[12],bytes[13],bytes[14],bytes[15]
        ))
    }
}

@MainActor
final class AppleCalendarSync: ObservableObject {
    static let shared = AppleCalendarSync()

    static let calendarsEnabledKey = "appleCalendarsEnabled"
    static let remindersEnabledKey = "appleRemindersEnabled"
    static let hiddenCalendarsKey = "appleHiddenCalendarIDs"
    static let defaultEventCalendarKey = "defaultAppleEventCalendarID"
    static let defaultReminderListKey = "defaultAppleReminderListID"

    @Published private(set) var calendarsAccess: AppleCalendarAccess = .notDetermined
    @Published private(set) var remindersAccess: AppleCalendarAccess = .notDetermined
    @Published var calendarsEnabled: Bool
    @Published var remindersEnabled: Bool
    @Published private(set) var eventCalendars: [AppleCalendarInfo] = []
    @Published private(set) var reminderLists: [AppleCalendarInfo] = []
    @Published private(set) var hiddenCalendarIDs: Set<String>
    @Published var defaultEventCalendarID: String {
        didSet { defaults.set(defaultEventCalendarID, forKey:Self.defaultEventCalendarKey) }
    }
    @Published var defaultReminderListID: String {
        didSet { defaults.set(defaultReminderListID, forKey:Self.defaultReminderListKey) }
    }
    @Published var busy = false
    @Published var message = ""

    private let backend: AppleStoreBackend
    private let defaults: UserDefaults
    private weak var agenda: Agenda?
    private var anchorMonth: CivilDay?
    private var storeObserver: AnyObject?
    private var activeObserver: AnyObject?
    private var pendingRefresh: Task<Void, Never>?

    init(backend: AppleStoreBackend? = nil, defaults: UserDefaults = .standard) {
        self.backend = backend ?? LiveEventKitBackend()
        self.defaults = defaults
        self.calendarsEnabled = defaults.bool(forKey:Self.calendarsEnabledKey)
        self.remindersEnabled = defaults.bool(forKey:Self.remindersEnabledKey)
        self.hiddenCalendarIDs = Set(defaults.stringArray(forKey:Self.hiddenCalendarsKey) ?? [])
        self.defaultEventCalendarID = defaults.string(forKey:Self.defaultEventCalendarKey) ?? ""
        self.defaultReminderListID = defaults.string(forKey:Self.defaultReminderListKey) ?? ""
    }

    var writableEventCalendars: [AppleCalendarInfo] {
        guard calendarsEnabled, calendarsAccess == .authorized else { return [] }
        return eventCalendars.filter(\.writable)
    }

    var writableReminderLists: [AppleCalendarInfo] {
        guard remindersEnabled, remindersAccess == .authorized else { return [] }
        return reminderLists.filter(\.writable)
    }

    var eventCalendarGroups: [AppleCalendarGroup] {
        Self.grouped(eventCalendars)
    }

    var reminderListGroups: [AppleCalendarGroup] {
        Self.grouped(reminderLists)
    }

    func writableDestinations(for kind: ItemKind) -> [AppleCalendarInfo] {
        kind == .event ? writableEventCalendars : writableReminderLists
    }

    func resolvedDefaultDestination(for kind: ItemKind) -> String {
        let configured = kind == .event ? defaultEventCalendarID : defaultReminderListID
        guard !configured.isEmpty else { return "" }
        return writableDestinations(for:kind).contains(where:{ $0.id == configured }) ? configured : ""
    }

    func isCalendarVisible(_ id: String) -> Bool {
        !hiddenCalendarIDs.contains(id)
    }

    func needsReauthorization(for kind: ItemKind) -> Bool {
        kind == .event
            ? (calendarsEnabled && calendarsAccess == .notDetermined)
            : (remindersEnabled && remindersAccess == .notDetermined)
    }

    func setCalendarVisible(_ id: String, visible: Bool) {
        if visible { hiddenCalendarIDs.remove(id) } else { hiddenCalendarIDs.insert(id) }
        defaults.set(Array(hiddenCalendarIDs).sorted(), forKey:Self.hiddenCalendarsKey)
        scheduleRefresh(delay:.milliseconds(50))
    }

    func start(_ store: Agenda, autoReauthorize: Bool = true) {
        agenda = store
        store.onExternalToggleDone = { [weak self] item in
            self?.toggleDone(item)
        }
        store.onExternalEdit = { [weak self] item, range, delete, ruleChanged in
            self?.saveExternal(item, range:range, delete:delete, updateRecurrence:ruleChanged)
        }
        if storeObserver == nil {
            storeObserver = backend.observeChanges { [weak self] in
                self?.scheduleRefresh(delay:.milliseconds(150))
            }
        }
        if activeObserver == nil {
            activeObserver = NotificationCenter.default.addObserver(
                forName:NSApplication.didBecomeActiveNotification,
                object:nil,
                queue:.main
            ) { [weak self] _ in
                Task { @MainActor in await self?.refresh() }
            }
        }
        Task {
            if autoReauthorize { await reauthorizeIfNeeded() }
            await refresh()
        }
    }

    func reauthorizeIfNeeded() async {
        if calendarsEnabled && backend.access(for:.event) == .notDetermined {
            await setCalendarsEnabled(true)
        }
        if remindersEnabled && backend.access(for:.task) == .notDetermined {
            await setRemindersEnabled(true)
        }
    }

    func showMonth(_ day: CivilDay) {
        let first = day.monthStart(.gregorian)
        guard first != anchorMonth else { return }
        anchorMonth = first
        if calendarsEnabled && calendarsAccess == .authorized {
            scheduleRefresh(delay:.milliseconds(100))
        }
    }

    func setCalendarsEnabled(_ enabled: Bool) async {
        message = ""
        if !enabled {
            calendarsEnabled = false
            defaults.set(false, forKey:Self.calendarsEnabledKey)
            await refresh()
            return
        }
        let current = backend.access(for:.event)
        calendarsAccess = current
        if current == .authorized {
            calendarsEnabled = true
            defaults.set(true, forKey:Self.calendarsEnabledKey)
            await refresh()
            return
        }
        if current == .denied {
            calendarsEnabled = false
            defaults.set(false, forKey:Self.calendarsEnabledKey)
            return
        }
        busy = true
        do {
            let granted = try await backend.requestAccess(for:.event)
            calendarsAccess = backend.access(for:.event)
            calendarsEnabled = granted && calendarsAccess == .authorized
            defaults.set(calendarsEnabled, forKey:Self.calendarsEnabledKey)
        } catch {
            calendarsAccess = backend.access(for:.event)
            calendarsEnabled = false
            defaults.set(false, forKey:Self.calendarsEnabledKey)
            message = error.localizedDescription
        }
        busy = false
        await refresh()
    }

    func setRemindersEnabled(_ enabled: Bool) async {
        message = ""
        if !enabled {
            remindersEnabled = false
            defaults.set(false, forKey:Self.remindersEnabledKey)
            await refresh()
            return
        }
        let current = backend.access(for:.task)
        remindersAccess = current
        if current == .authorized {
            remindersEnabled = true
            defaults.set(true, forKey:Self.remindersEnabledKey)
            await refresh()
            return
        }
        if current == .denied {
            remindersEnabled = false
            defaults.set(false, forKey:Self.remindersEnabledKey)
            return
        }
        busy = true
        do {
            let granted = try await backend.requestAccess(for:.task)
            remindersAccess = backend.access(for:.task)
            remindersEnabled = granted && remindersAccess == .authorized
            defaults.set(remindersEnabled, forKey:Self.remindersEnabledKey)
        } catch {
            remindersAccess = backend.access(for:.task)
            remindersEnabled = false
            defaults.set(false, forKey:Self.remindersEnabledKey)
            message = error.localizedDescription
        }
        busy = false
        await refresh()
    }

    func refresh() async {
        calendarsAccess = backend.access(for:.event)
        remindersAccess = backend.access(for:.task)

        if calendarsAccess == .authorized {
            eventCalendars = backend.calendars(for:.event)
        } else {
            eventCalendars = []
            if calendarsEnabled && calendarsAccess == .denied {
                calendarsEnabled = false
                defaults.set(false, forKey:Self.calendarsEnabledKey)
            }
        }

        if remindersAccess == .authorized {
            reminderLists = backend.calendars(for:.task)
        } else {
            reminderLists = []
            if remindersEnabled && remindersAccess == .denied {
                remindersEnabled = false
                defaults.set(false, forKey:Self.remindersEnabledKey)
            }
        }

        var combined: [AgendaItem] = []

        if calendarsEnabled && calendarsAccess == .authorized {
            let visibleIDs = Set(eventCalendars.map(\.id).filter { !hiddenCalendarIDs.contains($0) })
            let ranges = Self.fetchRanges(anchor:anchorMonth, today:CivilDay(Date()))
            combined += backend.fetchEvents(calendarIDs:visibleIDs, ranges:ranges)
        }

        if remindersEnabled && remindersAccess == .authorized {
            let visibleIDs = Set(reminderLists.map(\.id).filter { !hiddenCalendarIDs.contains($0) })
            combined += await backend.fetchReminders(calendarIDs:visibleIDs)
        }

        agenda?.setExternalItems(combined)
    }

    @discardableResult
    func createItem(_ item: AgendaItem, calendarID: String) -> Bool {
        do {
            try backend.createItem(item, calendarID:calendarID)
            agenda?.problem = nil
            scheduleRefresh(delay:.milliseconds(50))
            return true
        } catch {
            agenda?.problem = error.localizedDescription
            return false
        }
    }

    func saveExternal(_ item: AgendaItem, range: EditRange, delete: Bool, updateRecurrence: Bool = false) {
        let future = (range == .future || updateRecurrence) && item.apple?.recurring == true
        do {
            if delete {
                try backend.deleteItem(item, future:future)
            } else {
                try backend.updateItem(item, future:future, updateRecurrence:updateRecurrence)
            }
            agenda?.problem = nil
            scheduleRefresh(delay:.milliseconds(50))
        } catch {
            agenda?.problem = error.localizedDescription
        }
    }

    func toggleDone(_ item: AgendaItem) {
        do {
            try backend.toggleReminder(item)
            agenda?.problem = nil
            scheduleRefresh(delay:.milliseconds(50))
        } catch {
            agenda?.problem = error.localizedDescription
        }
    }

    func openPrivacySettings(for kind: ItemKind) {
        let anchor = kind == .event ? "Privacy_Calendars" : "Privacy_Reminders"
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func scheduleRefresh(delay: Duration) {
        pendingRefresh?.cancel()
        pendingRefresh = Task {
            try? await Task.sleep(for:delay)
            if !Task.isCancelled { await refresh() }
        }
    }

    static func fetchRanges(anchor: CivilDay?, today: CivilDay) -> [(Date, Date)] {
        let base = anchor ?? today.monthStart(.gregorian)
        let windowStart = base.moveMonth(-1, .gregorian).noon
        let windowEnd = base.moveMonth(2, .gregorian).noon
        let todayStart = today.adding(-1).noon
        let todayEnd = today.adding(2).noon
        if todayStart >= windowStart && todayEnd <= windowEnd {
            return [(windowStart, windowEnd)]
        }
        return [(windowStart, windowEnd), (todayStart, todayEnd)]
    }

    static func grouped(_ calendars: [AppleCalendarInfo]) -> [AppleCalendarGroup] {
        var order: [String] = []
        var map: [String: [AppleCalendarInfo]] = [:]
        for cal in calendars {
            let key = cal.sourceTitle.trimmingCharacters(in:.whitespacesAndNewlines)
            let name = key.isEmpty ? "Other" : key
            if map[name] == nil { order.append(name) }
            map[name, default:[]].append(cal)
        }
        return order.map { AppleCalendarGroup(sourceTitle:$0, calendars:map[$0] ?? []) }
    }
}

struct AppleCalendarPreferences: View {
    @ObservedObject var opt: Options
    @ObservedObject private var sync = AppleCalendarSync.shared

    var body: some View {
        SettingsGroup(opt.t("تقویم مک","macOS Calendar")) {
            Toggle(opt.t("نمایش رویدادهای تقویم مک","Show macOS Calendar events"), isOn:Binding(
                get: { sync.calendarsEnabled },
                set: { value in Task { await sync.setCalendarsEnabled(value) } }
            ))
            .disabled(sync.busy)

            Text(opt.t(
                "حساب‌های گوگل، آی‌کلود و سایر تقویم‌های متصل به تقویم مک به‌صورت خودکار نمایش داده می‌شوند.",
                "Includes Google, iCloud, and any other accounts connected in macOS System Settings → Internet Accounts."
            ))
            .font(vaz(12)).foregroundStyle(.secondary)

            if sync.needsReauthorization(for:.event) {
                HStack(spacing:10) {
                    Text(opt.t("پس از به‌روزرسانی برنامه، دسترسی به تقویم باید دوباره تأیید شود.",
                               "Calendar permission needs to be re-authorized after an update."))
                        .font(vaz(12)).foregroundStyle(.secondary)
                    Spacer()
                    Button(opt.t("تأیید مجدد دسترسی","Re-authorize")) {
                        Task { await sync.setCalendarsEnabled(true) }
                    }
                    .disabled(sync.busy)
                }
            }

            if sync.calendarsAccess == .denied {
                HStack(spacing:10) {
                    Text(opt.t("دسترسی به تقویم در تنظیمات سیستم بسته است.",
                               "Calendar access is turned off in System Settings."))
                        .font(vaz(12)).foregroundStyle(.secondary)
                    Spacer()
                    Button(opt.t("تنظیمات سیستم…","System Settings…")) {
                        sync.openPrivacySettings(for:.event)
                    }
                }
            }

            if sync.calendarsEnabled && sync.calendarsAccess == .authorized {
                if !sync.writableEventCalendars.isEmpty {
                    LabeledContent(opt.t("مقصد پیش‌فرض رویداد جدید","Default for new events")) {
                        Picker("", selection:$sync.defaultEventCalendarID) {
                            Label { Text(opt.t("روی این مک","On this Mac")) } icon: {
                                Image(nsImage:AppleCalendarInfo.menuColorDot(nil))
                            }.tag("")
                            ForEach(sync.writableEventCalendars) { cal in
                                Label { Text(cal.displayName) } icon: {
                                    Image(nsImage:AppleCalendarInfo.menuColorDot(cal.colorHex))
                                }.tag(cal.id)
                            }
                        }
                        .labelsHidden()
                        .environment(\.layoutDirection,.leftToRight)
                        .frame(maxWidth:220)
                    }
                }
                calendarList(groups:sync.eventCalendarGroups)
            }
        }

        SettingsGroup(opt.t("یادآورهای مک","macOS Reminders")) {
            Toggle(opt.t("نمایش یادآورهای مک به عنوان کار","Show macOS Reminders as tasks"), isOn:Binding(
                get: { sync.remindersEnabled },
                set: { value in Task { await sync.setRemindersEnabled(value) } }
            ))
            .disabled(sync.busy)

            if sync.needsReauthorization(for:.task) {
                HStack(spacing:10) {
                    Text(opt.t("پس از به‌روزرسانی برنامه، دسترسی به یادآورها باید دوباره تأیید شود.",
                               "Reminders permission needs to be re-authorized after an update."))
                        .font(vaz(12)).foregroundStyle(.secondary)
                    Spacer()
                    Button(opt.t("تأیید مجدد دسترسی","Re-authorize")) {
                        Task { await sync.setRemindersEnabled(true) }
                    }
                    .disabled(sync.busy)
                }
            }

            if sync.remindersAccess == .denied {
                HStack(spacing:10) {
                    Text(opt.t("دسترسی به یادآورها در تنظیمات سیستم بسته است.",
                               "Reminders access is turned off in System Settings."))
                        .font(vaz(12)).foregroundStyle(.secondary)
                    Spacer()
                    Button(opt.t("تنظیمات سیستم…","System Settings…")) {
                        sync.openPrivacySettings(for:.task)
                    }
                }
            }

            if sync.remindersEnabled && sync.remindersAccess == .authorized {
                if !sync.writableReminderLists.isEmpty {
                    LabeledContent(opt.t("مقصد پیش‌فرض کار جدید","Default for new tasks")) {
                        Picker("", selection:$sync.defaultReminderListID) {
                            Label { Text(opt.t("روی این مک","On this Mac")) } icon: {
                                Image(nsImage:AppleCalendarInfo.menuColorDot(nil))
                            }.tag("")
                            ForEach(sync.writableReminderLists) { list in
                                Label { Text(list.displayName) } icon: {
                                    Image(nsImage:AppleCalendarInfo.menuColorDot(list.colorHex))
                                }.tag(list.id)
                            }
                        }
                        .labelsHidden()
                        .environment(\.layoutDirection,.leftToRight)
                        .frame(maxWidth:220)
                    }
                }
                calendarList(groups:sync.reminderListGroups)
            }
        }

        if !sync.message.isEmpty {
            Text(sync.message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func calendarList(groups: [AppleCalendarGroup]) -> some View {
        if !groups.isEmpty {
            VStack(alignment:.leading,spacing:8) {
                ForEach(groups) { group in
                    VStack(alignment:.leading,spacing:5) {
                        Text(group.sourceTitle)
                            .font(vaz(11,bold:true))
                            .foregroundStyle(.secondary)
                        ForEach(group.calendars) { cal in
                            HStack(spacing:8) {
                                Circle().fill(cal.color).frame(width:8,height:8)
                                Text(cal.title).lineLimit(1)
                                if !cal.writable {
                                    Text(opt.t("فقط خواندنی","Read-only"))
                                        .font(vaz(10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength:8)
                                Toggle("", isOn:Binding(
                                    get: { sync.isCalendarVisible(cal.id) },
                                    set: { sync.setCalendarVisible(cal.id, visible:$0) }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
            .padding(.top,4)
        }
    }
}
