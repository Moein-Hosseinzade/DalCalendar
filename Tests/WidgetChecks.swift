import Foundation
import SwiftUI

@main
@MainActor
struct WidgetChecks {
    static func main() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("dalcalendar-widget-checks-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let options = Options(checkpoint: true)
        let agenda = Agenda(file: nil)
        let today = options.today
        let zone = options.zone
        let cal = CivilDay.calendar(.gregorian, zone)
        let start3pm = cal.date(from: DateComponents(year: today.year, month: today.month, day: today.day, hour: 15, minute: 0))!

        let longEventTitle = "جلسه بسیار طولانی هماهنگی تیم طراحی و بررسی کامل تمام ویجت‌های دسکتاپ مک برای نسخه ۱.۸ با متن اضافه جهت تست برش دقیق بدون تداخل"
        let longTaskTitle = "Very long English task title designed specifically to verify strict single-line tail truncation without colliding with timestamps or metadata badges on macOS widgets"

        let ev1 = AgendaItem(kind: .event, title: longEventTitle, date: today, start: start3pm)
        let tk1 = AgendaItem(kind: .task, title: longTaskTitle, date: today, done: false)
        let ov1 = AgendaItem(kind: .task, title: "کار معوقه طولانی جهت بررسی صفحه‌بندی و رادار کارهای عقب‌افتاده در ویجت", date: today.adding(-2), done: false)
        agenda.put(ev1)
        agenda.put(tk1)
        agenda.put(ov1)

        // Add 7 more tasks on today to exercise 6-item pagination in Mockup #20 and dynamic budgeting in Mockup #9
        for i in 1...7 {
            agenda.put(AgendaItem(kind: .task, title: "Task #\(i) — \(longTaskTitle)", date: today, done: false))
        }

        let weather = WeatherSnapshot(
            cityID: "tehran-ir",
            provider: .openMeteo,
            temperatureCelsius: 12.4,
            windSpeedKmh: 8,
            isDay: true,
            condition: .clearDay,
            fetchedAt: Date()
        )
        options.weatherEnabled = true

        // 1. Build, save, and reload snapshot
        let built = WidgetSnapshotSync.build(options: options, agenda: agenda, weatherSnapshot: weather)
        precondition(WidgetSharedStore.saveSnapshot(built, base: tmp), "Failed to save widget snapshot")
        let loaded = WidgetSharedStore.loadSnapshot(base: tmp)
        precondition(loaded == built, "WidgetSnapshot round-trip mismatch")
        precondition(loaded.items(on: today).count == 9, "Expected 9 items on today (1 event + 8 tasks)")
        precondition(loaded.overdue.count == 1, "Expected 1 overdue task")
        precondition(loaded.weather?.temperatureCelsius == 12.4, "Expected weather data in snapshot")

        // 2. Optimistic toggle from widget + host pending-action drain
        let targetWidgetTask = loaded.tasks(on: today).first { $0.id == tk1.id }!
        precondition(!targetWidgetTask.done, "Task should start unchecked")
        let toggled = WidgetSharedStore.toggleTaskOptimistically(
            itemID: targetWidgetTask.id,
            occurrenceDay: targetWidgetTask.occurrenceDay,
            rowID: targetWidgetTask.rowID,
            base: tmp
        )
        precondition(toggled, "Expected optimistic toggle to succeed")

        let afterOptimistic = WidgetSharedStore.loadSnapshot(base: tmp)
        precondition(afterOptimistic.tasks(on: today).first { $0.id == tk1.id }?.done == true, "Optimistic toggle should mark task done immediately")

        let applied = WidgetSnapshotSync.applyPendingActions(to: agenda, options: options, base: tmp)
        precondition(applied == 1, "Expected 1 pending action applied to host agenda")
        precondition(agenda.items.first { $0.id == tk1.id }?.done == true, "Host agenda task should now be done")
        precondition(WidgetSharedStore.loadPendingActions(base: tmp).isEmpty, "Pending actions queue should be drained")

        // 3. UI State stepping (global + per-widget isolation) & day-change normalization
        WidgetSharedStore.stepMonthOffset(by: 1, today: today, base: tmp)
        WidgetSharedStore.stepAgendaPage(by: 1, pageCount: 2, today: today, base: tmp)
        let ui1 = WidgetSharedStore.loadUIState(for: today, base: tmp)
        precondition(ui1.monthOffset == 1 && ui1.agendaPage == 1, "UI state did not persist month/page offsets")

        WidgetSharedStore.resetMonthOffset(today: today, base: tmp)
        precondition(WidgetSharedStore.loadUIState(for: today, base: tmp).monthOffset == 0, "Reset month offset failed")

        WidgetSharedStore.stepMonthOffset(by: -2, today: today, widgetKind: "DalCalendarWidget05_CompactMonthGrid", base: tmp)
        WidgetSharedStore.stepMonthOffset(by: 1, today: today, widgetKind: "DalCalendarWidget10_PanoramicBoard", base: tmp)
        WidgetSharedStore.stepAgendaPage(by: 1, pageCount: 3, today: today, widgetKind: "DalCalendarWidget09_AgendaCommandCenter", base: tmp)
        let isolated = WidgetSharedStore.loadUIState(for: today, base: tmp)
        precondition(isolated.monthOffset(for: "DalCalendarWidget05_CompactMonthGrid") == -2, "Widget #5 month offset should stay isolated")
        precondition(isolated.monthOffset(for: "DalCalendarWidget10_PanoramicBoard") == 1, "Widget #10 month offset should stay isolated")
        precondition(isolated.agendaPage(for: "DalCalendarWidget09_AgendaCommandCenter") == 1, "Widget #9 agenda page should persist")
        precondition(isolated.agendaPage(for: "DalCalendarWidget20_YearGlanceBoard") == 0, "Widget #20 agenda page should stay independent")

        WidgetSharedStore.resetMonthOffset(today: today, widgetKind: "DalCalendarWidget05_CompactMonthGrid", base: tmp)
        let afterReset5 = WidgetSharedStore.loadUIState(for: today, base: tmp)
        precondition(afterReset5.monthOffset(for: "DalCalendarWidget05_CompactMonthGrid") == 0, "Widget #5 reset should return to current month")
        precondition(afterReset5.monthOffset(for: "DalCalendarWidget10_PanoramicBoard") == 1, "Resetting Widget #5 must not reset Widget #10")

        let nextDayUI = WidgetSharedStore.loadUIState(for: today.adding(1), base: tmp)
        precondition(
            nextDayUI.monthOffset == 0 && nextDayUI.agendaPage == 0
                && nextDayUI.monthOffset(for: "DalCalendarWidget10_PanoramicBoard") == 0
                && nextDayUI.agendaPage(for: "DalCalendarWidget09_AgendaCommandCenter") == 0,
            "UI state should reset on day rollover"
        )

        // 4. Deep link URL round-trip
        let links: [WidgetDeepLink] = [
            .today,
            .day(CivilDay(2026, 12, 8)),
            .newItem(.event, CivilDay(2026, 12, 8)),
            .newItem(.task, nil),
            .convert(CivilDay(2026, 12, 8))
        ]
        for link in links {
            let parsed = WidgetDeepLink.parse(link.url)
            precondition(parsed == link, "Deep link round-trip failed for \(link.url)")
        }

        // 5. WidgetStyleConfig persistence, snapshot filtering, backward-compatible decode, and LocalBackup round-trip
        options.widgetStylePreset = .aurora
        options.widgetAppearance = .dark
        options.widgetCardContrast = .elevated
        options.widgetHolidayTone = .amber
        options.widgetUseCustomAccent = true
        options.widgetAccentColor = .emerald
        options.widgetShowDots = false
        options.widgetShowSecondaryDates = false
        options.widgetShowWeather = false
        options.widgetShowCompletedTasks = false

        let styledSnap = WidgetSnapshotSync.build(options: options, agenda: agenda, weatherSnapshot: nil)
        precondition(styledSnap.style.preset == .aurora, "Style preset not propagated")
        precondition(styledSnap.style.effectiveAccent(fallback: .cobalt) == .emerald, "Custom accent failed")
        precondition(styledSnap.style.resolvedScheme(system: .light) == .dark, "Appearance override failed")
        precondition(!styledSnap.secondary, "widgetShowSecondaryDates=false should hide secondary dates")
        precondition(!styledSnap.weatherEnabled && styledSnap.weather == nil, "widgetShowWeather=false should suppress widget weather")
        precondition(styledSnap.items(on: today).allSatisfy { !($0.kind == .task && $0.done) }, "Completed tasks should be filtered when widgetShowCompletedTasks=false")

        let backup = LocalBackup(items: agenda.items, options: options)
        let restoredOptions = Options(checkpoint: true)
        backup.apply(to: restoredOptions)
        precondition(restoredOptions.widgetStyle == options.widgetStyle, "LocalBackup should round-trip WidgetStyleConfig")

        // Verify legacy JSON without 'style' key decodes cleanly to .default
        let encoded = try! JSONEncoder().encode(styledSnap)
        var rawDict = try! JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        rawDict.removeValue(forKey: "style")
        let legacyData = try! JSONSerialization.data(withJSONObject: rawDict)
        let legacyDecoded = try! JSONDecoder().decode(WidgetSnapshot.self, from: legacyData)
        precondition(legacyDecoded.style == .default, "Legacy snapshot without style key should decode to .default")

        options.resetWidgetStyle()
        precondition(options.widgetStyle.preset == .system && options.widgetShowDots && options.widgetShowCompletedTasks, "resetWidgetStyle failed")

        // 6. Post-update widget extension reconcile policy, account email sanitization & 233-city widget search catalog
        precondition(WidgetAgendaItem.sanitizedSourceLabel("user.name@gmail.com").isEmpty, "Email calendar title should be stripped")
        precondition(WidgetAgendaItem.sanitizedSourceLabel("Work (user@example.com)") == "Work", "Inline email should be stripped while preserving calendar name")
        precondition(WidgetAgendaItem.sanitizedSourceLabel("یادآور") == "یادآور", "Non-email source label should be preserved")
        precondition(WidgetWorldCityCatalog.all.count >= 200, "Widget city catalog should load all bundled Weather cities")
        precondition(WidgetWorldCityCatalog.search(query: "مشهد").first?.id == "mashhad-ir", "Persian city search should find Mashhad")
        precondition(WidgetWorldCityCatalog.search(query: "tokyo").first?.id == "tokyo-jp", "English city search should find Tokyo")
        precondition(WidgetWorldCityCatalog.city(for: "london-gb")?.tz == "Europe/London", "City lookup should resolve verified IANA timezone")
        precondition(WidgetWorldCityCatalog.city(for: "Mashhad · مشهد")?.id == "mashhad-ir", "City lookup should resolve bilingual picker label")
        precondition(Set(WidgetWorldCityCatalog.all.map(\.pickerLabel)).count == WidgetWorldCityCatalog.all.count, "All city picker labels must be unique")

        precondition(WidgetSnapshotSync.extensionSyncAction(previousBuild: nil, currentBuild: "70") == .registerOnly, "Fresh install should registerOnly")
        precondition(WidgetSnapshotSync.extensionSyncAction(previousBuild: "69", currentBuild: "70") == .hardReloadAfterUpgrade, "Build change should hardReloadAfterUpgrade")
        precondition(WidgetSnapshotSync.extensionSyncAction(previousBuild: "70", currentBuild: "70") == .none, "Same build should be .none")
        precondition(WidgetSnapshotSync.extensionSyncAction(previousBuild: "69", currentBuild: "") == .none, "Empty build should be .none")

        print("WidgetChecks passed (\(loaded.items(on: today).count) today items, style/backup/reconcile/deep-link checks ok)")
    }
}
