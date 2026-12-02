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

    func title(persian: Bool) -> String {
        switch self {
        case .day: persian ? "روز" : "Day"
        case .monthDay: persian ? "ماه و روز" : "Month and day"
        case .yearMonthDay: persian ? "سال، ماه و روز" : "Year, month, and day"
        case .weekdayDay: persian ? "روز هفته و شمارهٔ روز" : "Weekday and day"
        case .weekdayMonthDay: persian ? "روز هفته، ماه و روز" : "Weekday, month, and day"
        case .fullDate: persian ? "تاریخ کامل با روز هفته" : "Full date with weekday"
        case .bothCalendars: persian ? "هر دو تقویم" : "Both calendars"
        }
    }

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

struct Occasion {
    let fa: String
    let en: String
    var religious = false
    var holiday = true
    var estimated = false
}
// 1405 annual edition, with selected non-holiday observances for the checkpoint months.
func occasions(_ day: CivilDay) -> [Occasion] {
    let p = day.parts(.persian)
    guard p.year == 1405 else {
        guard let year = p.year, (1406...1455).contains(year) else { return [] }
        let lunar = day.parts(.islamicUmmAlQura)
        guard let name = estimatedLunarNames[(lunar.month ?? 0)*100 + (lunar.day ?? 0)] else { return [] }
        return [.init(fa:name.0,en:name.1,religious:true,holiday:false,estimated:true)]
    }
    switch (p.month!,p.day!) {
    case (1,1),(1,2): return [.init(fa:"نوروز",en:"Nowruz"),.init(fa:"عید فطر",en:"Eid al-Fitr",religious:true)]
    case (1,3),(1,4): return [.init(fa:"نوروز",en:"Nowruz")]
    case (3,14): return [.init(fa:"رحلت امام خمینی",en:"Death of Ayatollah Khomeini"),.init(fa:"عید غدیر",en:"Eid al-Ghadir",religious:true)]
    case (1,12): return [.init(fa:"روز جمهوری اسلامی",en:"Islamic Republic Day",religious:false)]
    case (1,13): return [.init(fa:"روز طبیعت",en:"Nature Day",religious:false)]
    case (1,25): return [.init(fa:"شهادت امام جعفر صادق",en:"Martyrdom of Imam Jafar al-Sadiq",religious:true)]
    case (3,6): return [.init(fa:"عید قربان",en:"Eid al-Adha",religious:true)]
    case (3,15): return [.init(fa:"قیام ۱۵ خرداد",en:"15 Khordad uprising",religious:false)]
    case (4,3): return [.init(fa:"تاسوعا",en:"Tasua",religious:true)]
    case (4,4): return [.init(fa:"عاشورا",en:"Ashura",religious:true)]
    case (5,13): return [.init(fa:"اربعین",en:"Arbaeen",religious:true)]
    case (5,21): return [.init(fa:"رحلت پیامبر و شهادت امام حسن",en:"Death of the Prophet and martyrdom of Imam Hasan",religious:true)]
    case (5,22): return [.init(fa:"شهادت امام رضا",en:"Martyrdom of Imam Reza",religious:true)]
    case (5,30): return [.init(fa:"شهادت امام حسن عسکری",en:"Martyrdom of Imam Hasan al-Askari",religious:true)]
    case (6,8): return [.init(fa:"ولادت پیامبر و امام جعفر صادق",en:"Birth of the Prophet and Imam Jafar al-Sadiq",religious:true)]
    case (8,22): return [.init(fa:"شهادت حضرت فاطمه زهرا",en:"Martyrdom of Fatima",religious:true)]
    case (11,4): return [.init(fa:"نیمهٔ شعبان",en:"Birth of Imam Mahdi",religious:true)]
    case (11,22): return [.init(fa:"پیروزی انقلاب اسلامی",en:"Revolution Day",religious:false)]
    case (12,9): return [.init(fa:"شهادت امام علی",en:"Martyrdom of Imam Ali",religious:true)]
    case (12,19): return [.init(fa:"عید فطر",en:"Eid al-Fitr",religious:true)]
    case (12,20): return [.init(fa:"تعطیل عید فطر",en:"Eid al-Fitr holiday",religious:true)]
    case (12,29): return [.init(fa:"ملی شدن صنعت نفت",en:"Oil Nationalization Day",religious:false)]
    case (9,9): return [.init(fa:"ولادت حضرت فاطمه زهرا و روز زن", en:"Birth of Fatima and Women's Day", religious:true, holiday:false),
                        .init(fa:"روز جزایر سه‌گانهٔ خلیج فارس", en:"Persian Gulf Islands Day", holiday:false)]
    case (9,30): return [.init(fa:"شب یلدا",en:"Yalda Night",holiday:false)]
    case (10,2): return [.init(fa:"ولادت امام علی (ع) و روز پدر",en:"Birth of Imam Ali and Father's Day",religious:true)]
    case (10,14): return [.init(fa:"شهادت امام موسی کاظم (ع)",en:"Martyrdom of Imam Musa al-Kazim",religious:true,holiday:false)]
    case (10,16): return [.init(fa:"مبعث پیامبر (ص)",en:"Mab’ath",religious:true)]
    default: return []
    }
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

// Month/day estimates are displayed until an Iranian annual edition confirms the date.
private let estimatedLunarNames: [Int:(String,String)] = [
    109:("تاسوعا","Tasua"),110:("عاشورا","Ashura"),220:("اربعین","Arbaeen"),
    228:("رحلت پیامبر و شهادت امام حسن","Death of the Prophet and martyrdom of Imam Hasan"),
    308:("شهادت امام حسن عسکری","Martyrdom of Imam Hasan al-Askari"),
    317:("ولادت پیامبر و امام جعفر صادق","Birth of the Prophet and Imam Jafar al-Sadiq"),
    603:("شهادت حضرت فاطمه زهرا","Martyrdom of Fatima"),
    713:("ولادت امام علی","Birth of Imam Ali"),727:("مبعث پیامبر","Mab’ath"),
    815:("نیمهٔ شعبان","Birth of Imam Mahdi"),921:("شهادت امام علی","Martyrdom of Imam Ali"),
    1001:("عید فطر","Eid al-Fitr"),1002:("تعطیل عید فطر","Eid al-Fitr holiday"),
    1025:("شهادت امام جعفر صادق","Martyrdom of Imam Jafar al-Sadiq"),
    1210:("عید قربان","Eid al-Adha"),1218:("عید غدیر","Eid al-Ghadir")
]
