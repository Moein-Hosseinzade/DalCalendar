import SwiftUI

@main struct DalCalendarChecks {
    @MainActor static func main() throws {
        let day = CivilDay(2026,11,30)
        precondition(CivilDay.parse("۱۴۰۵/۹/۹",kind:.persian) == day)
        precondition(CivilDay.parse("2026-11-30",kind:.gregorian) == day)
        precondition(CivilDay.parse("1405/12/30",kind:.persian) == nil)
        precondition(CivilDay.parse("1405/x/9/9",kind:.persian) == nil)
        precondition(day.monthStart(.persian).parts(.persian).month == 9)
        let picker = DayPicker(kind:.persian,selection:day,choose:{_ in})
        let image = ImageRenderer(content:picker.background(.white).environment(\.colorScheme,.light))
        image.scale = 2
        guard let cg = image.cgImage else { throw CocoaError(.fileWriteUnknown) }
        let rep = NSBitmapImageRep(cgImage:cg)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/DatePicker.png"))

        let source = CivilDay.parse("۱۴۰۵/۶/۳۱",kind:.persian)!
        let short = CivilDay.parse("۱۴۰۵/۷/۳۰",kind:.persian)!
        var item = AgendaItem(title:"Rent",date:source)
        item.rule = RepeatRule(unit:.monthly,zoneID:"Asia/Tehran")
        precondition(item.occurrence(on:short,defaultSkip:false) != nil)
        precondition(item.occurrence(on:short,defaultSkip:true) == nil)
        let agenda = Agenda(file:nil); agenda.defaultSkip = false; agenda.put(item)
        let occurrence = agenda.on(short,CivilDay.utc).first!
        agenda.toggleDone(occurrence)
        precondition(agenda.on(short,CivilDay.utc).first!.done && !agenda.on(source,CivilDay.utc).first!.done)
        var modified = occurrence; modified.title = "Rent paid early"
        agenda.edit(modified,original:occurrence,range:.occurrence)
        precondition(agenda.on(short,CivilDay.utc).map(\.title) == ["Rent paid early"])
        let next = CivilDay.parse("۱۴۰۵/۸/۳۰",kind:.persian)!
        let future = agenda.on(next,CivilDay.utc).first!
        var move = future; move.title = "New rent"
        agenda.edit(move,original:future,range:.future)
        precondition(agenda.on(source,CivilDay.utc)[0].title == "Rent" && agenda.on(next,CivilDay.utc)[0].title == "New rent")
        var timed = AgendaItem(kind:.event,title:"Meeting",date:day,start:day.noon)
        timed.reminderMinutes = 15
        let fireAt = AgendaReminders.fireDate(timed,zone:CivilDay.utc)!
        precondition(fireAt == day.noon.addingTimeInterval(-900))
        let triggerComponents = AgendaReminders.triggerComponents(for:fireAt)
        precondition(triggerComponents.calendar?.identifier == .gregorian && triggerComponents.timeZone == CivilDay.utc)
        let enContent = AgendaReminders.notificationContent(for:timed,zone:CivilDay.utc,persian:false)
        precondition(enContent.title == "Meeting" && enContent.body == "At 12:00 PM" && enContent.userInfo["day"] as? String == "2026-11-30")
        let faContent = AgendaReminders.notificationContent(for:timed,zone:CivilDay.utc,persian:true)
        precondition(faContent.title == "Meeting" && faContent.body == "ساعت ۱۲:۰۰")
        let allDayEvent = AgendaItem(kind:.event,title:"Holiday",date:day)
        precondition(AgendaReminders.notificationContent(for:allDayEvent,zone:CivilDay.utc,persian:false).body == "Event reminder")
        precondition(AgendaReminders.notificationContent(for:allDayEvent,zone:CivilDay.utc,persian:true).body == "یادآوری رویداد")
        let end = day.adding(7)
        timed.rule = RepeatRule(unit:.weekly,zoneID:"Asia/Tehran",through:end)
        precondition(timed.occurrence(on:end,defaultSkip:false) != nil)
        precondition(timed.occurrence(on:end.adding(7),defaultSkip:false) == nil)
        let restored = try JSONDecoder().decode(AgendaItem.self,from:JSONEncoder().encode(timed))
        precondition(restored.rule?.through == end)
        precondition(CalendarExport.events([timed]).contains("UNTIL=20261207T202959Z"))
        var allDay = timed
        allDay.start = nil
        precondition(CalendarExport.events([allDay]).contains("UNTIL=20261207"))
        var daily = AgendaItem(title:"Daily task",date:day)
        daily.rule = RepeatRule(unit:.daily,zoneID:"Asia/Tehran",through:day.adding(3),excluded:[day.adding(2)])
        let decodedDaily = try JSONDecoder().decode(AgendaItem.self,from:JSONEncoder().encode(daily))
        precondition(decodedDaily.rule == daily.rule)
        let dailyAgenda = Agenda(file:nil)
        dailyAgenda.put(decodedDaily)
        precondition(dailyAgenda.on(day.adding(1),CivilDay.utc).count == 1)
        precondition(dailyAgenda.on(day.adding(2),CivilDay.utc).isEmpty)
        precondition(dailyAgenda.on(day.adding(3),CivilDay.utc).count == 1)
        precondition(dailyAgenda.on(day.adding(4),CivilDay.utc).isEmpty)
        dailyAgenda.toggleDone(dailyAgenda.on(day.adding(1),CivilDay.utc)[0])
        precondition(dailyAgenda.overdue(before:day.adding(4),zone:CivilDay.utc).map(\.date) == [day,day.adding(3)])

        var dailyEvent = AgendaItem(kind:.event,title:"Daily event",date:day,start:day.noon)
        dailyEvent.rule = daily.rule
        dailyEvent.reminderMinutes = 15
        let tomorrow = dailyEvent.occurrence(on:day.adding(1),defaultSkip:false)!
        precondition(tomorrow.start == day.adding(1).noon)
        precondition(AgendaReminders.fireDate(tomorrow,zone:CivilDay.utc) == day.adding(1).noon.addingTimeInterval(-900))
        let dailyExport = CalendarExport.events([dailyEvent])
        precondition(dailyExport.contains("RRULE:FREQ=DAILY;UNTIL=20261203T202959Z\r\n"))
        precondition(dailyExport.contains("EXDATE:20261202T120000Z\r\n"))

        let base = RemoteValues(timed)
        var mac = base; mac.title = "Team meeting"
        var google = base; google.start = day.noon.addingTimeInterval(3600)
        let merged = base.merge(local:mac,remote:google)
        precondition(merged?.title == mac.title && merged?.start == google.start)
        google.title = "Revised"
        precondition(base.merge(local:mac,remote:google) == nil)
        precondition(base.merge(local:mac,remote:google,preferLocal:true)?.title == mac.title)
        print("۹ آذر picker, conversion, daily and month-end recurrence, editing scopes, reminders and sync conflict checks passed.")
    }
}
