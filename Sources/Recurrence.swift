import Foundation

enum RepeatUnit: String, Codable, CaseIterable {
    case none, daily, weekly, monthly, yearly

    var usesDayOfMonth: Bool { self == .monthly || self == .yearly }
}
enum MissingDay: String, Codable, CaseIterable { case settings, last, skip }
enum EditRange { case occurrence, future, series }

struct RepeatRule: Codable, Equatable {
    var unit: RepeatUnit
    var missing: MissingDay = .settings
    var persian = true
    var zoneID: String
    var patternOrigin: CivilDay?
    var through: CivilDay?
    var excluded: Set<CivilDay> = []
    var completed: Set<CivilDay> = []

    func includes(_ day: CivilDay, since origin: CivilDay, defaultSkip: Bool) -> Bool {
        guard day >= origin, through.map({ day <= $0 }) ?? true, !excluded.contains(day) else { return false }
        let kind: Calendar.Identifier = persian ? .persian : .gregorian
        let pattern = patternOrigin ?? origin
        switch unit {
        case .none: return day == origin
        case .daily: return true
        case .weekly: return pattern.parts(kind).weekday == day.parts(kind).weekday
        case .yearly, .monthly:
            let a = pattern.parts(kind), b = day.parts(kind)
            guard unit == .monthly || a.month == b.month else { return false }
            if a.day == b.day { return true }
            let limit = CivilDay.calendar(kind).range(of:.day,in:.month,for:day.noon)!.count
            return missing != .skip && (missing != .settings || !defaultSkip) && a.day! > limit && b.day == limit
        }
    }
}
extension AgendaItem {
    func occurrence(on sourceDay: CivilDay, defaultSkip: Bool) -> Self? {
        guard let rule, rule.includes(sourceDay,since:date,defaultSkip:defaultSkip) else { return nil }
        var copy = self
        copy.occurrenceDay = sourceDay; copy.date = sourceDay
        copy.done = rule.completed.contains(sourceDay)
        if let start {
            let cal = CivilDay.calendar(.gregorian,TimeZone(identifier:rule.zoneID) ?? CivilDay.utc)
            let clock = cal.dateComponents([.hour,.minute],from:start)
            copy.start = cal.date(from:DateComponents(year:sourceDay.year,month:sourceDay.month,day:sourceDay.day,hour:clock.hour,minute:clock.minute))
        }
        return copy
    }
}

extension Agenda {
    func instances(_ day: CivilDay,_ zone: TimeZone) -> [AgendaItem] {
        let local = items.compactMap { item -> AgendaItem? in
            guard item.rule != nil else { return item.displayedDay(zone) == day ? item : nil }
            let offsets = item.start == nil ? [0] : [0,-1,1]
            return offsets.lazy.compactMap { item.occurrence(on:day.adding($0),defaultSkip:self.defaultSkip) }.first { $0.displayedDay(zone) == day }
        }
        let external = externalItems.filter { $0.displayedDay(zone) == day }
        return local + external
    }
    func toggleDone(_ item: AgendaItem) {
        if item.apple != nil {
            onExternalToggleDone?(item)
            return
        }
        if let day = item.occurrenceDay, var master = items.first(where:{$0.id == item.id}) {
            if item.done { master.rule?.completed.remove(day) } else { master.rule?.completed.insert(day) }
            put(master)
        } else { var edited = item; edited.done.toggle(); put(edited) }
    }
    func edit(_ changed: AgendaItem, original: AgendaItem, range: EditRange, delete: Bool = false) {
        if original.apple != nil {
            let ruleChanged = !delete && (changed.rule?.unit != original.rule?.unit || changed.rule?.through != original.rule?.through)
            onExternalEdit?(delete ? original : changed,range,delete,ruleChanged)
            return
        }
        guard let day = original.occurrenceDay, let index = items.firstIndex(where:{$0.id == original.id}),
              var oldRule = items[index].rule else {
            if delete { remove(original) } else { put(changed) }; return
        }
        var next = items
        var replacement = changed
        replacement.occurrenceDay = nil
        switch range {
        case .occurrence:
            oldRule.excluded.insert(day); next[index].rule = oldRule
            if !delete { replacement.id = UUID(); replacement.rule = nil; next.append(replacement) }
        case .future:
            let pattern = oldRule.patternOrigin ?? next[index].date
            if day == next[index].date { next.remove(at:index) }
            else { oldRule.through = day.adding(-1); next[index].rule = oldRule }
            if !delete {
                replacement.id = UUID()
                replacement.rule?.patternOrigin = replacement.date == day ? pattern : replacement.date
                replacement.rule?.completed = oldRule.completed.filter { $0 >= day }
                replacement.rule?.excluded = oldRule.excluded.filter { $0 >= day }
                next.append(replacement)
            }
        case .series:
            if delete { next.remove(at:index) }
            else {
                let delta = Int(replacement.date.noon.timeIntervalSince(day.noon) / 86400)
                replacement.date = next[index].date.adding(delta)
                if let pattern = oldRule.patternOrigin { replacement.rule?.patternOrigin = pattern.adding(delta) }
                if let start = replacement.start {
                    let zone = TimeZone(identifier:oldRule.zoneID) ?? CivilDay.utc
                    let cal = CivilDay.calendar(.gregorian,zone)
                    let days = Int(replacement.date.noon.timeIntervalSince(changed.date.noon) / 86400)
                    replacement.start = cal.date(byAdding:.day,value:days,to:start)
                }
                next[index] = replacement
            }
        }
        commit(next)
    }
    func overdue(before day:CivilDay,zone:TimeZone) -> [AgendaItem] {
        var result: [AgendaItem] = []
        for item in items where item.kind == .task && item.date < day {
            if let rule = item.rule {
                var cursor = item.date
                let last = min(day.adding(-1),rule.through ?? day)
                while cursor <= last {
                    if let row = item.occurrence(on:cursor,defaultSkip:defaultSkip), !row.done { result.append(row) }
                    cursor = cursor.adding(rule.unit == .weekly ? 7 : 1)
                }
            } else if !item.done { result.append(item) }
        }
        for item in externalItems where item.kind == .task && !item.done && item.date < day {
            result.append(item)
        }
        return result.sorted { $0.date < $1.date }
    }
}
