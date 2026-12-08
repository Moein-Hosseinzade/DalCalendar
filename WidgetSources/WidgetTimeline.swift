import CoreText
import Foundation
import WidgetKit

enum WidgetFontLoader {
    private static let registered: Void = {
        for name in ["Vazirmatn-Regular", "Vazirmatn-Bold"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()

    static func registerIfNeeded() {
        _ = registered
    }
}

struct DalWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let uiState: WidgetUIState

    var today: CivilDay {
        CivilDay(date, zone: snapshot.timeZone)
    }

    var primary: Calendar.Identifier {
        snapshot.primaryCalendar
    }

    var fa: Bool {
        snapshot.fa
    }

    static func current(now: Date = Date()) -> DalWidgetEntry {
        WidgetFontLoader.registerIfNeeded()
        let snap = WidgetSharedStore.loadSnapshot()
        let today = CivilDay(now, zone: snap.timeZone)
        let ui = WidgetSharedStore.loadUIState(for: today)
        return DalWidgetEntry(date: now, snapshot: snap, uiState: ui)
    }

    static func sample(now: Date = Date()) -> DalWidgetEntry {
        WidgetFontLoader.registerIfNeeded()
        let loaded = WidgetSharedStore.loadSnapshot()
        if !loaded.items.isEmpty || !loaded.overdue.isEmpty {
            let today = CivilDay(now, zone: loaded.timeZone)
            return DalWidgetEntry(date: now, snapshot: loaded, uiState: WidgetSharedStore.loadUIState(for: today))
        }
        let zone = loaded.timeZone
        let today = CivilDay(now, zone: zone)
        let fa = loaded.fa
        let cal = CivilDay.calendar(.gregorian, zone)
        func makeTime(_ hour: Int, _ minute: Int, day: CivilDay = today) -> Date {
            cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute)) ?? now
        }
        let sampleItems: [WidgetAgendaItem] = [
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-1", kind: .event,
                title: fa ? "کارخونه و هماهنگی تیم" : "Company Offsite",
                day: today, occurrenceDay: nil, start: nil, duration: nil,
                done: false, colorHex: 0x0087FF, sourceLabel: fa ? "کاری" : "Work", isApple: true
            ),
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-2", kind: .event,
                title: fa ? "تماس با استیو" : "Call with Steve",
                day: today, occurrenceDay: nil, start: makeTime(15, 0), duration: 3600,
                done: false, colorHex: 0x10B981, sourceLabel: fa ? "کاری" : "Work", isApple: true
            ),
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-3", kind: .task,
                title: fa ? "ارسال پروژه" : "Submit project release",
                day: today, occurrenceDay: nil, start: nil, duration: nil,
                done: false, colorHex: nil, sourceLabel: fa ? "محلی" : "Local", isApple: false
            ),
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-4", kind: .task,
                title: fa ? "پرداخت قبض موبایل" : "Pay mobile bill",
                day: today, occurrenceDay: nil, start: nil, duration: nil,
                done: false, colorHex: 0xF59E0B, sourceLabel: fa ? "یادآور" : "Reminders", isApple: true
            ),
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-5", kind: .event,
                title: fa ? "جلسه برنامه‌ریزی اسپرینت" : "Sprint Planning",
                day: today.adding(1), occurrenceDay: nil, start: makeTime(9, 0, day: today.adding(1)), duration: 3600,
                done: false, colorHex: 0x8B5CF6, sourceLabel: "iCloud", isApple: true
            )
        ]
        let sampleOverdue = [
            WidgetAgendaItem(
                id: UUID(), rowID: "sample-ov-1", kind: .task,
                title: fa ? "ارسال فاکتورهای ماه قبل" : "Send last month invoices",
                day: today.adding(-1), occurrenceDay: nil, start: nil, duration: nil,
                done: false, colorHex: nil, sourceLabel: fa ? "محلی" : "Local", isApple: false
            )
        ]
        var snap = loaded
        snap.items = sampleItems
        snap.overdue = sampleOverdue
        if snap.weather == nil {
            snap.weatherEnabled = true
            snap.weather = WidgetWeatherData(
                temperatureCelsius: 12,
                conditionRaw: "clearDay",
                cityFa: "تهران",
                cityEn: "Tehran",
                useFahrenheit: false,
                fetchedAt: now
            )
        }
        return DalWidgetEntry(date: now, snapshot: snap, uiState: WidgetUIState(dayISO: today.iso, monthOffset: 0, agendaPage: 0))
    }
}

struct DalWidgetProvider: TimelineProvider {
    let periodicMinutes: Int?

    init(periodicMinutes: Int? = nil) {
        self.periodicMinutes = periodicMinutes
    }

    func placeholder(in context: Context) -> DalWidgetEntry {
        .sample()
    }

    func getSnapshot(in context: Context, completion: @escaping (DalWidgetEntry) -> Void) {
        if context.isPreview {
            completion(.sample())
        } else {
            completion(.current())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DalWidgetEntry>) -> Void) {
        let now = Date()
        let entry = DalWidgetEntry.current(now: now)
        let zone = entry.snapshot.timeZone
        let cal = CivilDay.calendar(.gregorian, zone)
        let today = CivilDay(now, zone: zone)
        let tomorrow = today.adding(1)
        let nextMidnight = cal.date(
            from: DateComponents(year: tomorrow.year, month: tomorrow.month, day: tomorrow.day, hour: 0, minute: 0, second: 5)
        ) ?? now.addingTimeInterval(3600)

        var dates: Set<Date> = [now]

        // Refresh at each upcoming timed event start and end today.
        for item in entry.snapshot.events(on: today) {
            if let start = item.start {
                if start > now && start < nextMidnight {
                    dates.insert(start)
                }
                let end = start.addingTimeInterval(max(900, item.duration ?? 3600))
                if end > now && end < nextMidnight {
                    dates.insert(end)
                }
            }
        }

        // Optional periodic ticks (e.g. clock / time-blocking widgets).
        if let mins = periodicMinutes, mins > 0 {
            let step = TimeInterval(mins * 60)
            let floorTs = floor(now.timeIntervalSinceReferenceDate / step) * step
            var cursor = Date(timeIntervalSinceReferenceDate: floorTs + step)
            var count = 0
            while cursor < nextMidnight && count < 24 {
                dates.insert(cursor)
                cursor = cursor.addingTimeInterval(step)
                count += 1
            }
        }

        let sortedDates = dates.sorted()
        let entries = sortedDates.map { tick -> DalWidgetEntry in
            let tickDay = CivilDay(tick, zone: zone)
            var ui = entry.uiState
            ui.normalize(for: tickDay)
            return DalWidgetEntry(date: tick, snapshot: entry.snapshot, uiState: ui)
        }
        completion(Timeline(entries: entries, policy: .after(nextMidnight)))
    }
}
