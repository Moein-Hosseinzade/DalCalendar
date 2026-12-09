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

enum WidgetKindID {
    static let compactMonthGrid = "DalCalendarWidget05_CompactMonthGrid"
    static let agendaCommandCenter = "DalCalendarWidget09_AgendaCommandCenter"
    static let panoramicBoard = "DalCalendarWidget10_PanoramicBoard"
    static let weatherDualTime = "DalCalendarWidget13_WeatherDualTime"
    static let worldClocksBar = "DalCalendarWidget15_WorldClocksBar"
    static let yearGlanceBoard = "DalCalendarWidget20_YearGlanceBoard"
}

struct StepWidgetMonthIntent: AppIntent {
    static let title: LocalizedStringResource = "Step Calendar Month"
    static let description = IntentDescription("Moves the widget calendar forward or backward by one month.")

    @Parameter(title: "Delta")
    var delta: Int

    @Parameter(title: "Widget Kind")
    var widgetKind: String

    init() {
        self.delta = 0
        self.widgetKind = ""
    }

    init(delta: Int, widgetKind: String = "") {
        self.delta = delta
        self.widgetKind = widgetKind
    }

    func perform() async throws -> some IntentResult {
        let snapshot = WidgetSharedStore.loadSnapshot()
        let today = CivilDay(Date(), zone: snapshot.timeZone)
        if delta == 0 {
            WidgetSharedStore.resetMonthOffset(today: today, widgetKind: widgetKind)
        } else {
            WidgetSharedStore.stepMonthOffset(by: delta, today: today, widgetKind: widgetKind)
        }
        if widgetKind.isEmpty {
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        }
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

    @Parameter(title: "Widget Kind")
    var widgetKind: String

    init() {
        self.delta = 1
        self.pageCount = 1
        self.widgetKind = ""
    }

    init(delta: Int, pageCount: Int, widgetKind: String = "") {
        self.delta = delta
        self.pageCount = max(1, pageCount)
        self.widgetKind = widgetKind
    }

    func perform() async throws -> some IntentResult {
        let snapshot = WidgetSharedStore.loadSnapshot()
        let today = CivilDay(Date(), zone: snapshot.timeZone)
        WidgetSharedStore.stepAgendaPage(by: delta, pageCount: pageCount, today: today, widgetKind: widgetKind)
        if widgetKind.isEmpty {
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        }
        return .result()
    }
}

struct WidgetCityEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "City")
    static let defaultQuery = WidgetCityQuery()

    let id: String
    let nameFa: String
    let nameEn: String
    let countryEn: String
    let countryFa: String
    let tz: String

    var displayRepresentation: DisplayRepresentation {
        let title = nameFa.isEmpty || nameFa == nameEn ? nameEn : "\(nameEn) · \(nameFa)"
        if countryEn.isEmpty {
            return DisplayRepresentation(title: "\(title)")
        }
        return DisplayRepresentation(title: "\(title)", subtitle: "\(countryEn)")
    }

    init(city: WidgetSavedCity) {
        self.id = city.id
        self.nameFa = city.fa
        self.nameEn = city.en
        self.countryEn = city.countryEn
        self.countryFa = city.countryFa
        self.tz = city.tz
    }

    var savedCity: WidgetSavedCity {
        WidgetSavedCity(id: id, fa: nameFa, en: nameEn, tz: tz, countryEn: countryEn, countryFa: countryFa)
    }

    static let tehran = WidgetCityEntity(city: .tehran)
    static let london = WidgetCityEntity(city: .london)
    static let toronto = WidgetCityEntity(city: .toronto)
}

struct WidgetCityQuery: EntityStringQuery {
    func entities(for identifiers: [WidgetCityEntity.ID]) async throws -> [WidgetCityEntity] {
        identifiers.compactMap { id in
            WidgetWorldCityCatalog.city(for: id).map(WidgetCityEntity.init(city:))
        }
    }

    func entities(matching string: String) async throws -> [WidgetCityEntity] {
        WidgetWorldCityCatalog.search(query: string).map(WidgetCityEntity.init(city:))
    }

    func suggestedEntities() async throws -> [WidgetCityEntity] {
        WidgetWorldCityCatalog.all.map(WidgetCityEntity.init(city:))
    }

    func defaultResult() async -> WidgetCityEntity? {
        .tehran
    }
}

struct DualTimeWidgetConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Weather & Dual-Time City"
    static let description = IntentDescription("Choose the second city clock displayed on this widget.")

    @Parameter(title: "City")
    var city: WidgetCityEntity?
}

struct WorldClocksWidgetConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "World Clocks Cities"
    static let description = IntentDescription("Choose the three cities displayed on this widget.")

    @Parameter(title: "City 1")
    var city1: WidgetCityEntity?

    @Parameter(title: "City 2")
    var city2: WidgetCityEntity?

    @Parameter(title: "City 3")
    var city3: WidgetCityEntity?
}
