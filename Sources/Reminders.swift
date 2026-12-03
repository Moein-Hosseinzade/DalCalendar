import AppKit
import Foundation
import UserNotifications

@MainActor final class AgendaReminders: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = AgendaReminders()
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var alertStyle: UNAlertStyle = .banner
    private var update: Task<Void,Never>?
    private var onOpenDay: ((CivilDay) -> Void)?

    var notificationsBlocked: Bool {
        authorizationStatus == .denied || (authorizationStatus == .authorized && alertStyle == .none)
    }

    func install(onOpenDay: @escaping (CivilDay) -> Void) {
        self.onOpenDay = onOpenDay
        UNUserNotificationCenter.current().delegate = self
        refreshAuthorization()
    }

    func refreshAuthorization() {
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            authorizationStatus = settings.authorizationStatus
            alertStyle = settings.alertStyle
        }
    }

    static func openSystemNotificationSettings() {
        if let url = URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner,.list,.sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let iso = response.notification.request.content.userInfo["day"] as? String
        if let iso, let day = CivilDay.parse(iso,kind:.gregorian) {
            Task { @MainActor in self.onOpenDay?(day) }
        }
        completionHandler()
    }

    func refresh(_ agenda: Agenda,options:Options) {
        guard !options.checkpoint else { return }
        update?.cancel()
        update = Task {
            let center = UNUserNotificationCenter.current()
            let active = agenda.items.filter { $0.reminderMinutes != nil && !$0.done && $0.deletionPending != true }
            var settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            authorizationStatus = settings.authorizationStatus
            alertStyle = settings.alertStyle

            if !active.isEmpty && settings.authorizationStatus == .notDetermined {
                do {
                    _ = try await center.requestAuthorization(options:[.alert,.sound])
                    settings = await center.notificationSettings()
                    guard !Task.isCancelled else { return }
                    authorizationStatus = settings.authorizationStatus
                    alertStyle = settings.alertStyle
                } catch {
                    if !Task.isCancelled { agenda.problem = error.localizedDescription }
                    return
                }
            }

            let existing = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("agenda.") }
            guard !Task.isCancelled else { return }
            guard settings.authorizationStatus != .denied else {
                center.removePendingNotificationRequests(withIdentifiers:existing.map(\.identifier))
                return
            }

            let now = Date()
            var upcoming: [(Date,AgendaItem,TimeZone)] = []
            for item in active {
                let zone = item.rule.flatMap { TimeZone(identifier:$0.zoneID) } ?? options.zone
                if let rule = item.rule {
                    var day = max(CivilDay(now,zone:zone),item.date)
                    let end = min(rule.through ?? day.adding(366*8),day.adding(366*8))
                    var count = 0
                    while day <= end && count < 60 {
                        if let occurrence = item.occurrence(on:day,defaultSkip:agenda.defaultSkip), !occurrence.done,
                           let date = Self.fireDate(occurrence,zone:zone), date > now {
                            upcoming.append((date,occurrence,zone)); count += 1
                        }
                        day = day.adding(1)
                    }
                } else if let date = Self.fireDate(item,zone:zone), date > now {
                    upcoming.append((date,item,zone))
                }
            }
            let next = upcoming.sorted { $0.0 < $1.0 }.prefix(60)
            let ids = Set(next.map { "agenda." + $0.1.rowID })
            center.removePendingNotificationRequests(withIdentifiers:existing.map(\.identifier).filter { !ids.contains($0) })
            let persian = options.fa
            for (date,item,zone) in next {
                guard !Task.isCancelled else { return }
                let content = Self.notificationContent(for:item,zone:zone,persian:persian)
                let trigger = UNCalendarNotificationTrigger(dateMatching:Self.triggerComponents(for:date),repeats:false)
                do { try await center.add(.init(identifier:"agenda."+item.rowID,content:content,trigger:trigger)) }
                catch { if !Task.isCancelled { agenda.problem = error.localizedDescription }; return }
            }
        }
    }

    static func triggerComponents(for date: Date) -> DateComponents {
        var components = CivilDay.calendar(.gregorian).dateComponents([.year,.month,.day,.hour,.minute,.second],from:date)
        components.calendar = Calendar(identifier:.gregorian)
        components.timeZone = CivilDay.utc
        return components
    }

    static func notificationContent(for item: AgendaItem, zone: TimeZone, persian: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = item.title
        if let start = item.start {
            let parts = CivilDay.calendar(.gregorian,zone).dateComponents([.hour,.minute],from:start)
            let hour = parts.hour ?? 0, minute = parts.minute ?? 0
            if persian {
                let hh = hour < 10 ? "۰" + digits(hour) : digits(hour)
                let mm = minute < 10 ? "۰" + digits(minute) : digits(minute)
                content.body = "ساعت \(hh):\(mm)"
            } else {
                let period = hour >= 12 ? "PM" : "AM"
                let hour12 = hour % 12 == 0 ? 12 : hour % 12
                content.body = String(format:"At %d:%02d %@",hour12,minute,period)
            }
        } else {
            content.body = item.kind == .event
                ? (persian ? "یادآوری رویداد" : "Event reminder")
                : (persian ? "یادآوری کار" : "Task reminder")
        }
        content.sound = .default
        content.userInfo = ["day":item.displayedDay(zone).iso]
        return content
    }

    static func fireDate(_ item:AgendaItem,zone:TimeZone) -> Date? {
        guard let n = item.reminderMinutes else { return nil }
        if let start = item.start { return start.addingTimeInterval(Double(-n)*60) }
        return CivilDay.calendar(.gregorian,zone).date(from:DateComponents(year:item.date.year,month:item.date.month,day:item.date.day,hour:n/60,minute:n%60))
    }
}
