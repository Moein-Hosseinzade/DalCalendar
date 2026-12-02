import Foundation
import UserNotifications

@MainActor final class AgendaReminders {
    private var update: Task<Void,Never>?
    func refresh(_ agenda: Agenda,options:Options) {
        guard !options.checkpoint else { return }
        update?.cancel()
        update = Task {
            let center = UNUserNotificationCenter.current()
            let active = agenda.items.filter { $0.reminderMinutes != nil && !$0.done && $0.deletionPending != true }
            if !active.isEmpty {
                let settings = await center.notificationSettings()
                if settings.authorizationStatus == .notDetermined {
                    do { _ = try await center.requestAuthorization(options:[.alert,.sound]) }
                    catch { if !Task.isCancelled { agenda.problem = error.localizedDescription }; return }
                }
            }
            let existing = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("agenda.") }
            guard !Task.isCancelled else { return }
            let now = Date()
            var upcoming: [(Date,AgendaItem)] = []
            for item in active {
                let zone = item.rule.flatMap { TimeZone(identifier:$0.zoneID) } ?? options.zone
                if let rule = item.rule {
                    var day = max(CivilDay(now,zone:zone),item.date)
                    let end = min(rule.through ?? day.adding(366*8),day.adding(366*8))
                    var count = 0
                    while day <= end && count < 60 {
                        if let occurrence = item.occurrence(on:day,defaultSkip:agenda.defaultSkip), !occurrence.done,
                           let date = Self.fireDate(occurrence,zone:zone), date > now {
                            upcoming.append((date,occurrence)); count += 1
                        }
                        day = day.adding(1)
                    }
                } else if let date = Self.fireDate(item,zone:zone), date > now { upcoming.append((date,item)) }
            }
            let next = upcoming.sorted { $0.0 < $1.0 }.prefix(60)
            let ids = Set(next.map { "agenda." + $0.1.rowID })
            center.removePendingNotificationRequests(withIdentifiers:existing.map(\.identifier).filter { !ids.contains($0) })
            for (date,item) in next {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = "DalCalendar"; content.body = item.title; content.sound = .default
                var c = CivilDay.calendar(.gregorian).dateComponents([.year,.month,.day,.hour,.minute,.second],from:date)
                c.timeZone = CivilDay.utc
                let trigger = UNCalendarNotificationTrigger(dateMatching:c,repeats:false)
                do { try await center.add(.init(identifier:"agenda."+item.rowID,content:content,trigger:trigger)) }
                catch { if !Task.isCancelled { agenda.problem = error.localizedDescription }; return }
            }
        }
    }
    static func fireDate(_ item:AgendaItem,zone:TimeZone) -> Date? {
        guard let n = item.reminderMinutes else { return nil }
        if let start = item.start { return start.addingTimeInterval(Double(-n)*60) }
        return CivilDay.calendar(.gregorian,zone).date(from:DateComponents(year:item.date.year,month:item.date.month,day:item.date.day,hour:n/60,minute:n%60))
    }
}
