import Foundation

struct CivilDay: Codable, Hashable, Comparable, Identifiable {
    var year: Int
    var month: Int
    var day: Int
    var id: Self { self }
    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
    static let utc = TimeZone(secondsFromGMT: 0)!
    static func calendar(_ kind: Calendar.Identifier, _ zone: TimeZone = utc) -> Calendar {
        var result = Calendar(identifier: kind)
        result.timeZone = zone
        return result
    }
    init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }
    init(_ date: Date, zone: TimeZone = utc) {
        let c = Self.calendar(.gregorian, zone).dateComponents([.year,.month,.day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }
    var noon: Date { Self.calendar(.gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
    func parts(_ kind: Calendar.Identifier) -> DateComponents {
        Self.calendar(kind).dateComponents([.year, .month, .day, .weekday], from: noon)
    }
    func adding(_ n: Int) -> Self { Self(noon.addingTimeInterval(Double(n) * 86400)) }
    func monthStart(_ kind: Calendar.Identifier) -> Self { adding(1 - parts(kind).day!) }
    func moveMonth(_ offset: Int, _ kind: Calendar.Identifier) -> Self {
        Self(Self.calendar(kind).date(byAdding: .month, value: offset, to: monthStart(kind).noon)!)
    }
    func grid(_ kind: Calendar.Identifier) -> [Self] {
        let first = monthStart(kind)
        let lead = first.parts(kind).weekday! % 7
        let count = Self.calendar(kind).range(of: .day, in: .month, for: noon)!.count
        return (0..<((count + lead + 6) / 7 * 7)).map { first.adding($0 - lead) }
    }
    var iso: String { String(format:"%04d-%02d-%02d",year,month,day) }
    func todayLabel(_ kind: Calendar.Identifier, locale: Locale) -> String {
        if kind == .persian {
            let p = parts(kind)
            return "\(persianWeek[p.weekday!-1]) \(digits(p.day!)) \(heading(self,kind))"
        }
        let format = Date.FormatStyle(locale:locale,calendar:Self.calendar(kind),timeZone:Self.utc)
        return noon.formatted(format.weekday(.abbreviated).month(.abbreviated).day().year())
    }
    func yearProgress(_ kind: Calendar.Identifier) -> (fraction: Double, remaining: Int) {
        let cal = Self.calendar(kind)
        let elapsed = cal.ordinality(of: .day, in: .year, for: noon)! - 1
        let count = cal.range(of: .day, in: .year, for: noon)!.count
        return (Double(elapsed) / Double(count), count - elapsed)
    }
}
let persianMonths = ["فروردین","اردیبهشت","خرداد","تیر","مرداد","شهریور","مهر","آبان","آذر","دی","بهمن","اسفند"]
let westernMonths = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
let persianWeek = ["یکشنبه","دوشنبه","سه‌شنبه","چهارشنبه","پنجشنبه","جمعه","شنبه"]
func digits(_ value: Int) -> String {
    let numbers = Array("۰۱۲۳۴۵۶۷۸۹")
    return String(String(value).map { $0.wholeNumberValue.map { numbers[$0] } ?? $0 })
}
func heading(_ day: CivilDay, _ kind: Calendar.Identifier) -> String {
    let p = day.parts(kind)
    if kind == .persian { return "\(persianMonths[p.month!-1]) \(digits(p.year!))" }
    return "\(westernMonths[p.month!-1]) \(p.year!)"
}
func subtitle(_ day: CivilDay, primary: Calendar.Identifier) -> String {
    let first = day.monthStart(primary), last = day.moveMonth(1, primary).adding(-1)
    let kind: Calendar.Identifier = primary == .persian ? .gregorian : .persian
    let a = first.parts(kind), b = last.parts(kind)
    let names = kind == .gregorian ? westernMonths : persianMonths
    let year: (Int) -> String = kind == .gregorian ? { String($0) } : digits
    if a.year != b.year { return heading(first,kind) + " - " + heading(last,kind) }
    return "\(names[a.month!-1]) - \(names[b.month!-1]) \(year(b.year!))"
}

enum MenuBarDateFormat: String, CaseIterable, Codable {
    case day, monthDay, yearMonthDay, weekdayDay, weekdayMonthDay, fullDate, bothCalendars

    func display(_ date: CivilDay, primary: Calendar.Identifier) -> String {
        let persian = primary == .persian
        let parts = date.parts(primary)
        let day = persian ? digits(parts.day!) : String(parts.day!)
        switch self {
        case .day:
            return day
        case .monthDay:
            return monthAndDay(date,calendar:primary)
        case .yearMonthDay:
            let ascii = String(format:"%04d/%02d/%02d",parts.year!,parts.month!,parts.day!)
            guard persian else { return ascii }
            return ascii.map { $0.wholeNumberValue.map(digits) ?? String($0) }.joined()
        case .weekdayDay, .weekdayMonthDay:
            let weekdays = persian ? persianWeek : ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
            let weekday = weekdays[parts.weekday!-1]
            let detail = self == .weekdayDay ? day : monthAndDay(date,calendar:primary)
            return "\(weekday) \(detail)"
        case .fullDate:
            return date.todayLabel(primary,locale:Locale(identifier:"en_US"))
        case .bothCalendars:
            let secondary: Calendar.Identifier = persian ? .gregorian : .persian
            return monthAndDay(date,calendar:primary) + " · " + monthAndDay(date,calendar:secondary)
        }
    }

    private func monthAndDay(_ date: CivilDay, calendar: Calendar.Identifier) -> String {
        let parts = date.parts(calendar)
        if calendar == .persian {
            return "\(digits(parts.day!)) \(persianMonths[parts.month!-1])"
        }
        return "\(westernMonths[parts.month!-1]) \(parts.day!)"
    }
}

struct Occasion: Equatable {
    let fa: String
    let en: String
    var religious = false
    var holiday = true
    var estimated = false
}

struct IranianHijriDate: Equatable {
    let year: Int
    let month: Int
    let day: Int
    let monthLength: Int
    let estimated: Bool
}

// Official Iranian Hijri month lengths from the University of Tehran Calendar Center
// (https://calendar.ut.ac.ir) covering Persian years 1404–1406 (1406 verified against
// Calendar-1406-Edited.pdf). Years outside the published editions fall back to
// Foundation's civil tabular Islamic calendar (.islamicCivil) and are marked estimated.
private enum IranianHijri {
    // Anchor: 1 Ramadan 1446 = 12 Esfand 1403 = 2025-03-02.
    static let anchor = CivilDay(2025, 3, 2)
    static let anchorYear = 1446
    static let anchorMonth = 9
    // Last day covered by the published 1406 annual edition: 29 Esfand 1406 = 22 Shawwal 1449.
    static let confirmedStart = CivilDay(2025, 3, 21) // 1 Farvardin 1404
    static let confirmedEnd = CivilDay(2028, 3, 19)   // 29 Esfand 1406

    // Consecutive month lengths starting at 1446/09 (Ramadan 1446) through 1449/10 (Shawwal 1449).
    static let officialMonthLengths: [Int] = [
        // 1446: Ramadan..Dhu al-Hijjah (1404/01–04)
        29, 29, 29, 30,
        // 1447: Muharram..Dhu al-Hijjah (1404/04–1405/03)
        29, 30, 30, 29, 30, 30, 30, 29, 30, 29, 29, 29,
        // 1448: Muharram..Dhu al-Hijjah (1405/03–1406/03)
        30, 29, 30, 29, 30, 30, 30, 29, 30, 29, 30, 29,
        // 1449: Muharram..Shawwal (1406/03–1406/12; Shawwal 1449 seamlessly joins .islamicCivil)
        30, 29, 29, 30, 29, 30, 30, 29, 30, 29
    ]

    static func date(for day: CivilDay) -> IranianHijriDate {
        if day >= confirmedStart && day <= confirmedEnd {
            let offset = Int(round(day.noon.timeIntervalSince(anchor.noon) / 86400))
            var remaining = offset
            var y = anchorYear
            var m = anchorMonth
            for length in officialMonthLengths {
                if remaining < length {
                    return IranianHijriDate(year: y, month: m, day: remaining + 1, monthLength: length, estimated: false)
                }
                remaining -= length
                m += 1
                if m > 12 { m = 1; y += 1 }
            }
        }
        let cal = CivilDay.calendar(.islamicCivil)
        let parts = cal.dateComponents([.year, .month, .day], from: day.noon)
        let length = cal.range(of: .day, in: .month, for: day.noon)?.count ?? 30
        return IranianHijriDate(
            year: parts.year ?? 0,
            month: parts.month ?? 0,
            day: parts.day ?? 0,
            monthLength: length,
            estimated: true
        )
    }
}

private let lunarHolidayNames: [Int: (String, String)] = [
    109: ("تاسوعا", "Tasua"),
    110: ("عاشورا", "Ashura"),
    220: ("اربعین", "Arbaeen"),
    228: ("رحلت پیامبر و شهادت امام حسن", "Death of the Prophet and martyrdom of Imam Hasan"),
    308: ("شهادت امام حسن عسکری", "Martyrdom of Imam Hasan al-Askari"),
    317: ("ولادت پیامبر و امام جعفر صادق", "Birth of the Prophet and Imam Jafar al-Sadiq"),
    603: ("شهادت حضرت فاطمه زهرا", "Martyrdom of Fatima"),
    713: ("ولادت امام علی (ع) و روز پدر", "Birth of Imam Ali and Father's Day"),
    727: ("مبعث پیامبر (ص)", "Mab’ath"),
    815: ("نیمهٔ شعبان", "Birth of Imam Mahdi"),
    921: ("شهادت امام علی", "Martyrdom of Imam Ali"),
    1001: ("عید فطر", "Eid al-Fitr"),
    1002: ("تعطیل عید فطر", "Eid al-Fitr holiday"),
    1025: ("شهادت امام جعفر صادق", "Martyrdom of Imam Jafar al-Sadiq"),
    1210: ("عید قربان", "Eid al-Adha"),
    1218: ("عید غدیر", "Eid al-Ghadir")
]

private let lunarObservanceNames: [Int: (String, String)] = [
    620: ("ولادت حضرت فاطمه زهرا و روز زن", "Birth of Fatima and Women's Day"),
    725: ("شهادت امام موسی کاظم (ع)", "Martyrdom of Imam Musa al-Kazim")
]

func occasions(_ day: CivilDay) -> [Occasion] {
    let p = day.parts(.persian)
    guard let month = p.month, let dayOfMonth = p.day, let weekday = p.weekday else { return [] }
    var solarHolidays: [Occasion] = []
    var solarObservances: [Occasion] = []
    switch (month, dayOfMonth) {
    case (1, 1), (1, 2), (1, 3), (1, 4):
        solarHolidays.append(.init(fa: "نوروز", en: "Nowruz"))
    case (1, 12):
        solarHolidays.append(.init(fa: "روز جمهوری اسلامی", en: "Islamic Republic Day"))
    case (1, 13):
        solarHolidays.append(.init(fa: "روز طبیعت", en: "Nature Day"))
    case (3, 14):
        solarHolidays.append(.init(fa: "رحلت امام خمینی", en: "Death of Ayatollah Khomeini"))
    case (3, 15):
        solarHolidays.append(.init(fa: "قیام ۱۵ خرداد", en: "15 Khordad uprising"))
    case (9, 9):
        solarObservances.append(.init(fa: "روز جزایر سه‌گانهٔ خلیج فارس", en: "Persian Gulf Islands Day", holiday: false))
    case (9, 30):
        solarObservances.append(.init(fa: "شب یلدا", en: "Yalda Night", holiday: false))
    case (11, 22):
        solarHolidays.append(.init(fa: "پیروزی انقلاب اسلامی", en: "Revolution Day"))
    case (12, 29):
        solarHolidays.append(.init(fa: "ملی شدن صنعت نفت", en: "Oil Nationalization Day"))
    default:
        break
    }

    let lunar = IranianHijri.date(for: day)
    let lunarKey = lunar.month * 100 + lunar.day
    var lunarOccasions: [Occasion] = []
    if let name = lunarHolidayNames[lunarKey] {
        lunarOccasions.append(.init(fa: name.0, en: name.1, religious: true, holiday: true, estimated: lunar.estimated))
    }
    // Martyrdom of Imam Reza falls on the last day of Safar (29 or 30 Safar).
    if lunar.month == 2 && lunar.day == lunar.monthLength {
        lunarOccasions.append(.init(fa: "شهادت امام رضا", en: "Martyrdom of Imam Reza", religious: true, holiday: true, estimated: lunar.estimated))
    }
    // Quds Day falls on the last Friday of Ramadan.
    if lunar.month == 9 && weekday == 6 && lunar.day + 7 > lunar.monthLength {
        lunarOccasions.append(.init(fa: "روز جهانی قدس", en: "Quds Day", religious: true, holiday: true, estimated: lunar.estimated))
    }
    if let name = lunarObservanceNames[lunarKey] {
        lunarOccasions.append(.init(fa: name.0, en: name.1, religious: true, holiday: false, estimated: lunar.estimated))
    }

    return solarHolidays + lunarOccasions + solarObservances
}

struct RegionalHoliday {
    let region: String
    let fa: String
    let en: String
}
// The first release snapshot covers US federal observed dates and Canadian
// countrywide dates in the 2026 CRA list. Provinces have separate calendars.
func regionalHolidays(_ d: CivilDay, regions: Set<String>) -> [RegionalHoliday] {
    let us: [String:(String,String)] = [
        "01-01":("سال نو","New Year's Day"),"01-19":("روز مارتین لوتر کینگ","Martin Luther King Jr. Day"),
        "02-16":("زادروز واشینگتن","Washington's Birthday"),"05-25":("روز یادبود","Memorial Day"),
        "06-19":("جونتینث","Juneteenth"),"07-03":("تعطیلی روز استقلال","Independence Day (observed)"),
        "07-04":("روز استقلال","Independence Day"),"09-07":("روز کارگر","Labor Day"),
        "10-12":("روز کلمب","Columbus Day"),"11-11":("روز کهنه‌سربازان","Veterans Day"),
        "11-26":("روز شکرگزاری","Thanksgiving"),"12-25":("کریسمس","Christmas Day")]
    let ca: [String:(String,String)] = [
        "01-01":("سال نو","New Year's Day"),"04-03":("جمعهٔ نیک","Good Friday"),
        "04-06":("دوشنبهٔ عید پاک","Easter Monday"),"05-18":("روز ویکتوریا","Victoria Day"),
        "07-01":("روز کانادا","Canada Day"),"09-07":("روز کارگر","Labour Day"),
        "09-30":("روز حقیقت و آشتی","Truth and Reconciliation"),"10-12":("روز شکرگزاری","Thanksgiving"),
        "11-11":("روز یادبود","Remembrance Day"),"12-25":("کریسمس","Christmas Day"),
        "12-26":("باکسینگ دی","Boxing Day")]
    if d == CivilDay(2027,1,1) {
        return regions.intersection(["US","CA"]).sorted().map { .init(region:$0,fa:"سال نو",en:"New Year's Day") }
    }
    guard d.year == 2026 else { return [] }
    let key = String(format:"%02d-%02d",d.month,d.day)
    return [("US",us),("CA",ca)].compactMap { region, names in
        guard regions.contains(region), let name = names[key] else { return nil }
        return .init(region:region,fa:name.0,en:name.1)
    }
}
