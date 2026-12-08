import AppIntents
import Foundation
import WidgetKit

struct ToggleWidgetTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Task"
    static let description = IntentDescription("Checks or unchecks a task in DalCalendar.")

    @Parameter(title: "Item ID")
    var itemID: String

    @Parameter(title: "Row ID")
    var rowID: String

    @Parameter(title: "Occurrence Day ISO")
    var occurrenceDayISO: String

    init() {
        self.itemID = ""
        self.rowID = ""
        self.occurrenceDayISO = ""
    }

    init(item: WidgetAgendaItem) {
        self.itemID = item.id.uuidString
        self.rowID = item.rowID
        self.occurrenceDayISO = item.occurrenceDay?.iso ?? ""
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: itemID) else { return .result() }
        let occDay: CivilDay?
        let parts = occurrenceDayISO.split(separator: "-").compactMap { Int($0) }
        if parts.count == 3 {
            occDay = CivilDay(parts[0], parts[1], parts[2])
        } else {
            occDay = nil
        }
        _ = WidgetSharedStore.toggleTaskOptimistically(
            itemID: uuid,
            occurrenceDay: occDay,
            rowID: rowID
        )
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct StepWidgetMonthIntent: AppIntent {
    static let title: LocalizedStringResource = "Step Calendar Month"
    static let description = IntentDescription("Moves the widget calendar forward or backward by one month.")

    @Parameter(title: "Delta")
    var delta: Int

    init() {
        self.delta = 0
    }

    init(delta: Int) {
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        let snapshot = WidgetSharedStore.loadSnapshot()
        let today = CivilDay(Date(), zone: snapshot.timeZone)
        if delta == 0 {
            WidgetSharedStore.resetMonthOffset(today: today)
        } else {
            WidgetSharedStore.stepMonthOffset(by: delta, today: today)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct StepWidgetAgendaPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Change Agenda Page"
    static let description = IntentDescription("Flips through pages of today's events and tasks.")

    @Parameter(title: "Delta")
    var delta: Int

    @Parameter(title: "Page Count")
    var pageCount: Int

    init() {
        self.delta = 1
        self.pageCount = 1
    }

    init(delta: Int, pageCount: Int) {
        self.delta = delta
        self.pageCount = max(1, pageCount)
    }

    func perform() async throws -> some IntentResult {
        let snapshot = WidgetSharedStore.loadSnapshot()
        let today = CivilDay(Date(), zone: snapshot.timeZone)
        WidgetSharedStore.stepAgendaPage(by: delta, pageCount: pageCount, today: today)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
