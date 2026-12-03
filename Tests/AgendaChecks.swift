import Foundation

@main struct AgendaChecks {
    @MainActor static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let url = dir.appendingPathComponent("items.json")
        let a = Agenda(file:url), day = CivilDay(2026,11,30)
        var task = AgendaItem(title:"خرید نان",date:day)
        a.put(task); task.done = true; a.put(task)
        let event = AgendaItem(kind:.event,title:"Meeting,\nجلسه",date:day)
        a.put(event)
        let read = Agenda(file:url)
        precondition(read.items.count == 2 && read.items.first?.done == true)
        let options = Options(checkpoint:true)
        precondition(options.menuBarAgendaIndicator == .doubleDot)
        options.menuBarAgendaIndicator = .countBadge
        options.menuBarDateFormat = .bothCalendars
        options.countdownColor = .plum
        options.keepPopupOpen = false
        let json = try JSONEncoder().encode(LocalBackup(items:read.items,options:options))
        let backup = try JSONDecoder().decode(LocalBackup.self,from:json)
        try backup.validate()
        precondition(backup.items == read.items)
        precondition(Options(checkpoint:true).menuBarDateFormat == .day)
        precondition(backup.menuBarDateFormat == .bothCalendars)
        precondition(CountdownColor.allCases.count == 20)
        precondition(Options(checkpoint:true).countdownColor == .cobalt)
        precondition(backup.countdownColor == .plum)
        precondition(Options(checkpoint:true).keepPopupOpen == true)
        precondition(backup.keepPopupOpen == false)
        var legacyJSON = try JSONSerialization.jsonObject(with:json) as! [String:Any]
        legacyJSON.removeValue(forKey:"menuBarDateFormat")
        legacyJSON.removeValue(forKey:"countdownColor")
        legacyJSON.removeValue(forKey:"keepPopupOpen")
        let legacy = try JSONDecoder().decode(LocalBackup.self,from:JSONSerialization.data(withJSONObject:legacyJSON))
        try legacy.validate()
        precondition(legacy.menuBarDateFormat == nil)
        precondition(legacy.countdownColor == nil)
        precondition(legacy.keepPopupOpen == nil)
        let migratedURL = dir.appendingPathComponent("DalCalendar/agenda.json")
        let legacyData = try Data(contentsOf:url)
        let migrated = Agenda(file:migratedURL,migratingFrom:url)
        precondition(migrated.problem == nil && migrated.items == read.items)
        let copiedData = try Data(contentsOf:migratedURL)
        precondition(copiedData == legacyData)
        migrated.remove(task)
        precondition(migrated.problem == nil && migrated.items == [event])
        let survivingLegacy = try Data(contentsOf:url)
        precondition(survivingLegacy == legacyData)
        precondition(Agenda(file:migratedURL,migratingFrom:url).items == [event])

        let badLegacy = dir.appendingPathComponent("bad.json")
        try Data("invalid json".utf8).write(to:badLegacy)
        let blockedURL = dir.appendingPathComponent("blocked/agenda.json")
        let blocked = Agenda(file:blockedURL,migratingFrom:badLegacy)
        precondition(blocked.problem != nil && !blocked.commit([]))
        precondition(!FileManager.default.fileExists(atPath:blockedURL.path))

        let damagedData = Data("damaged agenda".utf8)
        try damagedData.write(to:migratedURL)
        let damaged = Agenda(file:migratedURL,migratingFrom:url)
        precondition(damaged.problem != nil && !damaged.commit([]))
        let survivingDestination = try Data(contentsOf:migratedURL)
        precondition(survivingDestination == damagedData)

        let missing = dir.appendingPathComponent("missing/agenda.json")
        let fresh = Agenda(file:blockedURL,migratingFrom:missing)
        precondition(fresh.problem == nil && fresh.items.isEmpty && fresh.commit([event]))
        precondition(backup.menuBarAgendaIndicator == .countBadge)
        legacyJSON.removeValue(forKey:"menuBarAgendaIndicator")
        let original = try JSONDecoder().decode(LocalBackup.self,from:JSONSerialization.data(withJSONObject:legacyJSON))
        precondition(original.menuBarAgendaIndicator == nil)
        let emptySummary = AgendaIndicatorSummary([])
        let eventSummary = AgendaIndicatorSummary([event])
        let taskSummary = AgendaIndicatorSummary([task])
        let mixedSummary = AgendaIndicatorSummary(read.instances(day,CivilDay.utc))
        precondition(mixedSummary.events == 1 && mixedSummary.tasks == 1 && mixedSummary.total == 2)
        precondition(MenuBarAgendaIndicator.allCases.count == 11)
        for style in MenuBarAgendaIndicator.allCases {
            precondition(style.image(for:emptySummary,persian:false) == nil)
            precondition((style.image(for:mixedSummary,persian:true) == nil) == (style == .off))
        }
        let dots = MenuBarAgendaIndicator.doubleDot
        precondition(dots.image(for:eventSummary,persian:false)?.size.width == 6)
        precondition(dots.image(for:taskSummary,persian:false) == nil)
        precondition(dots.image(for:mixedSummary,persian:false)?.size.width == 6)

        let indicatorAgenda = Agenda(file:nil)
        var recurring = AgendaItem(title:"Daily task",date:day.adding(-1))
        recurring.rule = RepeatRule(unit:.daily,zoneID:"UTC")
        indicatorAgenda.put(recurring)
        indicatorAgenda.put(event)
        var taskToday = indicatorAgenda.instances(day,CivilDay.utc).first { $0.kind == .task }!
        precondition(dots.image(for:AgendaIndicatorSummary(indicatorAgenda.instances(day,CivilDay.utc)),persian:false)?.size.width == 15)
        indicatorAgenda.toggleDone(taskToday)
        let checked = AgendaIndicatorSummary(indicatorAgenda.instances(day,CivilDay.utc))
        precondition(checked.tasks == 1 && dots.taskCount(for:checked) == 0)
        precondition(dots.image(for:checked,persian:false)?.size.width == 6)
        taskToday = indicatorAgenda.instances(day,CivilDay.utc).first { $0.kind == .task }!
        indicatorAgenda.toggleDone(taskToday)
        let unchecked = AgendaIndicatorSummary(indicatorAgenda.instances(day,CivilDay.utc))
        precondition(dots.taskCount(for:unchecked) == 1)
        precondition(dots.image(for:unchecked,persian:false)?.size.width == 15)
        precondition(dots.statusImage(for:emptySummary,persian:false) == nil)
        precondition(dots.statusImage(for:unchecked,persian:false)?.size.width == 19)
        let bell = MenuBarAgendaIndicator.bell
        precondition(bell.statusImage(for:eventSummary,persian:false)?.isTemplate ==
                     bell.image(for:eventSummary,persian:false)?.isTemplate)
        let ics = CalendarExport.events(read.items)
        precondition(ics.contains("DTSTART;VALUE=DATE:20261130") && ics.contains("Meeting\\,\\nجلسه"))
        let regions: Set<String> = ["CA","US"]
        precondition(regionalHolidays(CivilDay(2026,12,23),regions:regions).isEmpty)
        precondition(regionalHolidays(CivilDay(2026,12,25),regions:regions).count == 2)
        precondition(!occasions(CivilDay(2026,11,26)).contains { $0.holiday })
        precondition(regionalHolidays(CivilDay(2026,11,26),regions:regions).map(\.region) == ["US"])
        a.remove(task)
        precondition(a.items == [event])
        func update(_ tag: String, code: Int = 200) -> GitHubUpdateStatus {
            GitHubUpdateStatus.result(data:Data(#"{"tag_name":"\#(tag)"}"#.utf8),
                                      statusCode:code,installedVersion:"0.12.4")
        }
        precondition(update("v0.13.0") == .available("0.13.0"))
        precondition(update("v0.12.10") == .available("0.12.10"))
        precondition(update("v0.12.4") == .current)
        precondition(update("v0.12.3") == .current)
        precondition(update("v0.13.0-beta.1") == .failed)
        precondition(update("v0.13.0",code:404) == .noRelease)
        precondition(update("v0.13.0",code:403) == .failed)
        precondition(SystemServices.shouldPrompt(for:.available("0.16.0"),manual:false,lastPromptedVersion:nil) == "0.16.0")
        precondition(SystemServices.shouldPrompt(for:.available("0.16.0"),manual:false,lastPromptedVersion:"0.16.0") == nil)
        precondition(SystemServices.shouldPrompt(for:.available("0.16.1"),manual:false,lastPromptedVersion:"0.16.0") == "0.16.1")
        precondition(SystemServices.shouldPrompt(for:.available("0.16.0"),manual:true,lastPromptedVersion:"0.16.0") == "0.16.0")
        precondition(SystemServices.shouldPrompt(for:.current,manual:true,lastPromptedVersion:nil) == nil)
        print("GitHub update status and version comparison checks passed.")
        print("Local agenda, migration, backup, menu-bar indicators, ICS, and holiday checks passed.")
    }
}
