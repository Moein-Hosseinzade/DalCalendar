import EventKit
import Foundation

@MainActor
private final class MockAppleBackend: AppleStoreBackend {
    var eventAccess: AppleCalendarAccess = .notDetermined
    var reminderAccess: AppleCalendarAccess = .notDetermined
    var grantOnRequest = true
    var eventCals: [AppleCalendarInfo] = []
    var reminderCals: [AppleCalendarInfo] = []
    var events: [AgendaItem] = []
    var reminders: [AgendaItem] = []
    var lastUpdateFuture: Bool?
    var lastUpdateRecurrence: Bool?
    var lastDeleteFuture: Bool?
    var changeHandler: (@MainActor () -> Void)?

    func access(for kind: ItemKind) -> AppleCalendarAccess {
        kind == .event ? eventAccess : reminderAccess
    }

    func requestAccess(for kind: ItemKind) async throws -> Bool {
        if kind == .event { eventAccess = grantOnRequest ? .authorized : .denied }
        else { reminderAccess = grantOnRequest ? .authorized : .denied }
        return grantOnRequest
    }

    func calendars(for kind: ItemKind) -> [AppleCalendarInfo] {
        kind == .event ? eventCals : reminderCals
    }

    func fetchEvents(calendarIDs: Set<String>, ranges: [(Date, Date)]) -> [AgendaItem] {
        events.filter { item in
            guard let id = item.apple?.calendarID else { return false }
            return calendarIDs.contains(id)
        }
    }

    func fetchReminders(calendarIDs: Set<String>) async -> [AgendaItem] {
        reminders.filter { item in
            guard let id = item.apple?.calendarID else { return false }
            return calendarIDs.contains(id)
        }
    }

    func createItem(_ item: AgendaItem, calendarID: String) throws {
        let pool = item.kind == .event ? eventCals : reminderCals
        guard let cal = pool.first(where:{ $0.id == calendarID }), cal.writable else {
            throw AppleSyncError(message:"Read-only or missing calendar")
        }
        var created = item
        created.apple = AppleLink(
            kind: item.kind,
            identifier: UUID().uuidString,
            occurrenceStart: item.start ?? item.date.noon,
            calendarID: cal.id,
            calendarTitle: cal.title,
            sourceTitle: cal.sourceTitle,
            locked: !cal.writable,
            duration: item.start != nil ? 3600 : nil,
            span: item.start == nil ? 1 : nil,
            colorHex: cal.colorHex,
            recurring: item.rule != nil
        )
        if item.kind == .event { events.append(created) } else { reminders.append(created) }
    }

    func updateItem(_ item: AgendaItem, future: Bool, updateRecurrence: Bool) throws {
        guard let link = item.apple, !link.locked else { throw AppleSyncError(message:"Locked") }
        lastUpdateFuture = future
        lastUpdateRecurrence = updateRecurrence
        if link.kind == .event {
            if let idx = events.firstIndex(where:{ $0.apple?.identifier == link.identifier }) {
                events[idx].title = item.title
                events[idx].date = item.date
                events[idx].start = item.start
                if updateRecurrence {
                    events[idx].rule = item.rule
                    events[idx].apple?.recurring = item.rule != nil
                }
            }
        } else {
            if let idx = reminders.firstIndex(where:{ $0.apple?.identifier == link.identifier }) {
                reminders[idx].title = item.title
                reminders[idx].date = item.date
                reminders[idx].done = item.done
                if updateRecurrence {
                    reminders[idx].rule = item.rule
                    reminders[idx].apple?.recurring = item.rule != nil
                }
            }
        }
    }

    func deleteItem(_ item: AgendaItem, future: Bool) throws {
        guard let link = item.apple, !link.locked else { throw AppleSyncError(message:"Locked") }
        lastDeleteFuture = future
        if link.kind == .event {
            events.removeAll { $0.apple?.identifier == link.identifier }
        } else {
            reminders.removeAll { $0.apple?.identifier == link.identifier }
        }
    }

    func toggleReminder(_ item: AgendaItem) throws {
        guard let link = item.apple, !link.locked else { throw AppleSyncError(message:"Locked") }
        if let idx = reminders.firstIndex(where:{ $0.apple?.identifier == link.identifier }) {
            reminders[idx].done.toggle()
        }
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) -> AnyObject? {
        changeHandler = handler
        return NSObject()
    }
}

@main struct AppleSyncChecks {
    @MainActor static func main() async {
        let suite = "local.jey.PersianCalendar.AppleSyncChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }

        let backend = MockAppleBackend()
        let googleWork = AppleCalendarInfo(id:"g-work",title:"Work",sourceTitle:"Google",kind:.event,writable:true,colorHex:0x4285F4)
        let googleHolidays = AppleCalendarInfo(id:"g-hol",title:"Holidays",sourceTitle:"Google",kind:.event,writable:false,colorHex:0x0F9D58)
        let icloudHome = AppleCalendarInfo(id:"ic-home",title:"Home",sourceTitle:"iCloud",kind:.event,writable:true,colorHex:0xFF9500)
        let remPersonal = AppleCalendarInfo(id:"rem-1",title:"Reminders",sourceTitle:"iCloud",kind:.task,writable:true,colorHex:0x007AFF)
        backend.eventCals = [googleWork, googleHolidays, icloudHome]
        backend.reminderCals = [remPersonal]

        let today = CivilDay(2026,11,30)
        backend.events = [
            AgendaItem(kind:.event,title:"Standup",date:today,start:today.noon,apple:AppleLink(
                kind:.event,identifier:"ev-1",occurrenceStart:today.noon,calendarID:"g-work",
                calendarTitle:"Work",sourceTitle:"Google",locked:false,duration:1800,span:nil,colorHex:0x4285F4,recurring:false
            )),
            AgendaItem(kind:.event,title:"Public Holiday",date:today,apple:AppleLink(
                kind:.event,identifier:"ev-2",occurrenceStart:today.noon,calendarID:"g-hol",
                calendarTitle:"Holidays",sourceTitle:"Google",locked:true,duration:nil,span:1,colorHex:0x0F9D58,recurring:false
            ))
        ]
        backend.reminders = [
            AgendaItem(kind:.task,title:"Pay rent",date:today.adding(-1),done:false,apple:AppleLink(
                kind:.task,identifier:"rem-ev-1",occurrenceStart:nil,calendarID:"rem-1",
                calendarTitle:"Reminders",sourceTitle:"iCloud",locked:false,duration:nil,span:nil,colorHex:0x007AFF,recurring:false
            ))
        ]

        let agenda = Agenda(file:nil)
        let localTask = AgendaItem(title:"Local note",date:today)
        agenda.put(localTask)

        let sync = AppleCalendarSync(backend:backend,defaults:defaults)
        sync.start(agenda)

        // Request access and enable both macOS Calendar & Reminders.
        await sync.setCalendarsEnabled(true)
        await sync.setRemindersEnabled(true)
        precondition(sync.calendarsEnabled && sync.calendarsAccess == .authorized)
        precondition(sync.remindersEnabled && sync.remindersAccess == .authorized)
        precondition(sync.eventCalendarGroups.count == 2)
        precondition(googleWork.displayName == "Work (Google)")
        precondition(sync.writableEventCalendars.map(\.id) == ["g-work","ic-home"])

        // Local agenda stays clean while merged queries include EventKit items.
        precondition(agenda.items == [localTask])
        precondition(agenda.on(today,CivilDay.utc).count == 3)
        precondition(agenda.overdue(before:today,zone:CivilDay.utc).map(\.title) == ["Pay rent"])

        // Per-calendar visibility toggle hides Holidays immediately.
        sync.setCalendarVisible("g-hol",visible:false)
        await sync.refresh()
        precondition(agenda.on(today,CivilDay.utc).count == 2)
        precondition(!agenda.externalItems.contains(where:{ $0.title == "Public Holiday" }))

        // Default destination resolution works for writable calendars and falls back for read-only.
        sync.defaultEventCalendarID = "g-work"
        precondition(sync.resolvedDefaultDestination(for:.event) == "g-work")
        sync.defaultEventCalendarID = "g-hol"
        precondition(sync.resolvedDefaultDestination(for:.event) == "")

        // Create a new event in a specific account calendar.
        let newEvent = AgendaItem(kind:.event,title:"Lunch",date:today,start:today.noon.addingTimeInterval(3600))
        precondition(sync.createItem(newEvent,calendarID:"ic-home"))
        await sync.refresh()
        precondition(agenda.externalItems.contains(where:{ $0.title == "Lunch" && $0.apple?.sourceTitle == "iCloud" }))

        // Create a repeating event in an external account calendar.
        var repeatingEvent = AgendaItem(kind:.event,title:"Gym",date:today,start:today.noon.addingTimeInterval(7200))
        repeatingEvent.rule = RepeatRule(unit:.weekly,zoneID:"UTC")
        precondition(sync.createItem(repeatingEvent,calendarID:"g-work"))
        await sync.refresh()
        precondition(agenda.externalItems.contains(where:{ $0.title == "Gym" && $0.apple?.recurring == true }))

        // Toggle reminder completion via Agenda.
        let reminder = agenda.overdue(before:today,zone:CivilDay.utc)[0]
        agenda.toggleDone(reminder)
        await sync.refresh()
        precondition(agenda.overdue(before:today,zone:CivilDay.utc).isEmpty)

        // Edit and delete an external event via Agenda.
        var edited = agenda.externalItems.first(where:{ $0.title == "Standup" })!
        edited.title = "Daily Standup"
        agenda.edit(edited,original:edited,range:.series)
        await sync.refresh()
        precondition(agenda.externalItems.contains(where:{ $0.title == "Daily Standup" }))

        let toDelete = agenda.externalItems.first(where:{ $0.title == "Daily Standup" })!
        agenda.edit(toDelete,original:toDelete,range:.series,delete:true)
        await sync.refresh()
        precondition(!agenda.externalItems.contains(where:{ $0.title == "Daily Standup" }))
        // Deleting one event must leave other events and reminders untouched.
        precondition(agenda.externalItems.contains(where:{ $0.title == "Lunch" }))
        precondition(agenda.externalItems.contains(where:{ $0.title == "Pay rent" }))
        // Read-only calendar items cannot be deleted.
        sync.setCalendarVisible("g-hol",visible:true)
        await sync.refresh()
        let readOnly = agenda.externalItems.first(where:{ $0.title == "Public Holiday" })!
        agenda.edit(readOnly,original:readOnly,range:.series,delete:true)
        await sync.refresh()
        precondition(agenda.problem != nil)
        precondition(agenda.externalItems.contains(where:{ $0.title == "Public Holiday" }))

        // Recurring macOS Calendar event honors occurrence vs future scope for edit and delete.
        let recurring = AgendaItem(kind:.event,title:"Weekly Sync",date:today,start:today.noon,apple:AppleLink(
            kind:.event,identifier:"ev-rec",occurrenceStart:today.noon,calendarID:"g-work",
            calendarTitle:"Work",sourceTitle:"Google",locked:false,duration:1800,span:nil,colorHex:0x4285F4,recurring:true
        ),rule:RepeatRule(unit:.weekly,zoneID:"UTC"))
        backend.events.append(recurring)
        await sync.refresh()
        let recOriginal = agenda.externalItems.first(where:{ $0.apple?.identifier == "ev-rec" })!
        var recEdited = recOriginal
        recEdited.title = "Weekly Sync (Updated)"
        agenda.edit(recEdited,original:recOriginal,range:.occurrence)
        precondition(backend.lastUpdateFuture == false && backend.lastUpdateRecurrence == false)
        agenda.edit(recEdited,original:recOriginal,range:.future)
        precondition(backend.lastUpdateFuture == true && backend.lastUpdateRecurrence == false)

        // Editing repeat frequency or end date updates recurrence rules and forces future scope on recurring events.
        var recChangedRule = recOriginal
        recChangedRule.rule = RepeatRule(unit:.monthly,zoneID:"UTC",through:today.adding(90))
        agenda.edit(recChangedRule,original:recOriginal,range:.occurrence)
        precondition(backend.lastUpdateFuture == true && backend.lastUpdateRecurrence == true)
        await sync.refresh()
        let recAfterMonthly = agenda.externalItems.first(where:{ $0.apple?.identifier == "ev-rec" })!
        precondition(recAfterMonthly.rule?.unit == .monthly && recAfterMonthly.rule?.through == today.adding(90))

        // Clearing repeat rule removes recurrence cleanly.
        var recCleared = recAfterMonthly
        recCleared.rule = nil
        agenda.edit(recCleared,original:recAfterMonthly,range:.future)
        precondition(backend.lastUpdateRecurrence == true)
        await sync.refresh()
        precondition(agenda.externalItems.first(where:{ $0.apple?.identifier == "ev-rec" })?.rule == nil)

        // Custom recurrence detection vs standard interval=1 rules (including CalDAV/Google redundant BYMONTHDAY/BYDAY).
        let standardRule = LiveEventKitBackend.recurrenceRule(from:RepeatRule(unit:.yearly,zoneID:"UTC",through:today.adding(365)))!
        precondition(!LiveEventKitBackend.hasCustomRecurrence([standardRule]))
        let roundTripped = LiveEventKitBackend.repeatRule(from:[standardRule])
        precondition(roundTripped?.unit == .yearly && roundTripped?.through == today.adding(365))

        let dec10 = CivilDay(2026,12,10).noon
        let googleMonthly10 = EKRecurrenceRule(
            recurrenceWith:.monthly, interval:1,
            daysOfTheWeek:nil, daysOfTheMonth:[10], monthsOfTheYear:nil,
            weeksOfTheYear:nil, daysOfTheYear:nil, setPositions:nil, end:nil
        )
        precondition(!LiveEventKitBackend.hasCustomRecurrence([googleMonthly10], startDate:dec10))
        let customMonthly10And25 = EKRecurrenceRule(
            recurrenceWith:.monthly, interval:1,
            daysOfTheWeek:nil, daysOfTheMonth:[10, 25], monthsOfTheYear:nil,
            weeksOfTheYear:nil, daysOfTheYear:nil, setPositions:nil, end:nil
        )
        precondition(LiveEventKitBackend.hasCustomRecurrence([customMonthly10And25], startDate:dec10))
        let customDesc = LiveEventKitBackend.customRecurrenceDescriptions([customMonthly10And25])
        precondition(customDesc?.en.contains("day 10, 25") == true && customDesc?.fa.contains("روز ۱۰، ۲۵") == true)

        let biweeklyRule = EKRecurrenceRule(recurrenceWith:.weekly,interval:2,end:nil)
        precondition(LiveEventKitBackend.hasCustomRecurrence([biweeklyRule]))
        precondition(LiveEventKitBackend.customRecurrenceDescriptions([biweeklyRule])?.en == "Every 2 weeks")

        agenda.edit(recOriginal,original:recOriginal,range:.future,delete:true)
        precondition(backend.lastDeleteFuture == true)

        // Simulated upgrade: prefs still enabled, TCC reset to notDetermined -> auto re-authorize hides button once granted.
        let upgradeBackend = MockAppleBackend()
        upgradeBackend.eventAccess = .notDetermined
        upgradeBackend.eventCals = [googleWork, googleHolidays]
        let upgradeSync = AppleCalendarSync(backend:upgradeBackend,defaults:defaults)
        let upgradeAgenda = Agenda(file:nil)
        upgradeSync.start(upgradeAgenda, autoReauthorize:false)
        await upgradeSync.refresh()
        precondition(upgradeSync.needsReauthorization(for:.event))
        await upgradeSync.reauthorizeIfNeeded()
        precondition(!upgradeSync.needsReauthorization(for:.event) && upgradeSync.calendarsAccess == .authorized)

        print("Apple Calendar & Reminders sync checks passed.")
    }
}
