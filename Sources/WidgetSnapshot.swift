import Darwin
import Foundation
import SwiftUI
#if !DAL_WIDGET_EXTENSION
import AppKit
import CoreServices
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

enum WidgetConstants {
    static let appGroupID = "group.local.jey.PersianCalendar"
    static let mutationNotification = Notification.Name("local.jey.PersianCalendar.widgetMutation")
    static let urlScheme = "dalcalendar"
}

enum WidgetItemKind: String, Codable, Equatable, Sendable {
    case task
    case event
}

struct WidgetAgendaItem: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var rowID: String
    var kind: WidgetItemKind
    var title: String
    var day: CivilDay
    var occurrenceDay: CivilDay?
    var start: Date?
    var duration: Double?
    var done: Bool
    var colorHex: UInt32?
    var sourceLabel: String
    var isApple: Bool

    var safeSourceLabel: String {
        Self.sanitizedSourceLabel(sourceLabel)
    }

    static func sanitizedSourceLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = trimmed.replacingOccurrences(
            of: #"\S+@\S+\.\S+"#,
            with: "",
            options: .regularExpression
        )
        .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "()[]·•-–—:,")))
        return cleaned
    }

    var accentColor: Color {
        if let hex = colorHex {
            return Color(
                .sRGB,
                red: Double((hex >> 16) & 0xFF) / 255.0,
                green: Double((hex >> 8) & 0xFF) / 255.0,
                blue: Double(hex & 0xFF) / 255.0
            )
        }
        return kind == .event
            ? Color(.sRGB, red: 0.0, green: 0.53, blue: 1.0)
            : Color(.sRGB, red: 0.96, green: 0.62, blue: 0.04)
    }
}

struct WidgetWeatherData: Codable, Equatable, Sendable {
    var temperatureCelsius: Double
    var conditionRaw: String
    var cityFa: String
    var cityEn: String
    var useFahrenheit: Bool
    var fetchedAt: Date

    func cityName(persian: Bool) -> String {
        persian && !cityFa.isEmpty ? cityFa : cityEn
    }

    func shortTemperature(persian: Bool) -> String {
        let converted = useFahrenheit ? (temperatureCelsius * 9.0 / 5.0 + 32.0) : temperatureCelsius
        let rounded = Int(converted.rounded())
        let absVal = abs(rounded)
        let numStr = persian ? digits(absVal) : String(absVal)
        let sign = rounded < 0 ? (persian ? "−" : "-") : ""
        return sign + numStr + "°"
    }

    var symbolName: String {
        switch conditionRaw {
        case "clearDay": "sun.max.fill"
        case "clearNight": "moon.stars.fill"
        case "cloudy": "cloud.fill"
        case "rain": "cloud.rain.fill"
        case "snow": "snowflake"
        case "wind": "wind"
        default: "sun.max.fill"
        }
    }

    func conditionTitle(persian: Bool) -> String {
        switch conditionRaw {
        case "clearDay": persian ? "آفتابی" : "Clear"
        case "clearNight": persian ? "شب صاف" : "Clear night"
        case "cloudy": persian ? "ابری" : "Cloudy"
        case "rain": persian ? "بارانی" : "Rain"
        case "snow": persian ? "برفی" : "Snow"
        case "wind": persian ? "بادی" : "Windy"
        default: persian ? "آفتابی" : "Clear"
        }
    }
}

enum WidgetStylePreset: String, CaseIterable, Codable, Equatable, Sendable {
    case system
    case midnight
    case obsidian
    case tinted
    case warmPaper
    case aurora

    func title(persian: Bool) -> String {
        switch self {
        case .system: persian ? "شیشه‌ای سیستم" : "System Glass"
        case .midnight: persian ? "سرمه‌ای شب" : "Midnight Ink"
        case .obsidian: persian ? "مشکی خالص" : "Obsidian"
        case .tinted: persian ? "هم‌رنگ اصلی" : "Accent Tint"
        case .warmPaper: persian ? "کاغذی گرم" : "Warm Sand"
        case .aurora: persian ? "شفق رنگی" : "Aurora"
        }
    }

    var forcesDarkSurface: Bool {
        self == .midnight || self == .obsidian
    }
}

enum WidgetAppearanceMode: String, CaseIterable, Codable, Equatable, Sendable {
    case system
    case light
    case dark

    func title(persian: Bool) -> String {
        switch self {
        case .system: persian ? "ظاهر مک" : "Follow Mac"
        case .light: persian ? "همیشه روشن" : "Light"
        case .dark: persian ? "همیشه تیره" : "Dark"
        }
    }
}

enum WidgetCardContrast: String, CaseIterable, Codable, Equatable, Sendable {
    case subtle
    case balanced
    case elevated

    func title(persian: Bool) -> String {
        switch self {
        case .subtle: persian ? "ملایم" : "Subtle"
        case .balanced: persian ? "متعادل" : "Balanced"
        case .elevated: persian ? "کنتراست بالا" : "High Contrast"
        }
    }
}

enum WidgetHolidayTone: String, CaseIterable, Codable, Equatable, Sendable {
    case red
    case coral
    case amber
    case accent

    func title(persian: Bool) -> String {
        switch self {
        case .red: persian ? "قرمز کلاسیک" : "Classic Red"
        case .coral: persian ? "مرجانی ملایم" : "Soft Coral"
        case .amber: persian ? "طلایی گرم" : "Warm Gold"
        case .accent: persian ? "هم‌رنگ اصلی" : "Match Accent"
        }
    }
}

struct WidgetStyleConfig: Codable, Equatable, Sendable {
    var preset: WidgetStylePreset = .system
    var appearance: WidgetAppearanceMode = .system
    var cardContrast: WidgetCardContrast = .balanced
    var holidayTone: WidgetHolidayTone = .red
    var useCustomAccent: Bool = false
    var customAccentColor: CountdownColor = .cobalt
    var showDots: Bool = true
    var showSecondaryDates: Bool = true
    var showWeather: Bool = true
    var showCompletedTasks: Bool = true

    static let `default` = WidgetStyleConfig()

    func effectiveAccent(fallback: CountdownColor) -> CountdownColor {
        useCustomAccent ? customAccentColor : fallback
    }

    func resolvedScheme(system: ColorScheme) -> ColorScheme {
        if preset.forcesDarkSurface && appearance == .system {
            return .dark
        }
        switch appearance {
        case .system: return system
        case .light: return .light
        case .dark: return .dark
        }
    }

    func accentColor(scheme: ColorScheme, fallback: CountdownColor, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary }
        return effectiveAccent(fallback: fallback).color(in: scheme, forText: scheme == .light)
    }

    func accentBarColor(scheme: ColorScheme, fallback: CountdownColor, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary }
        return effectiveAccent(fallback: fallback).color(in: scheme, forText: false)
    }

    func cardFill(scheme: ColorScheme, fallback: CountdownColor, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary.opacity(0.08) }
        let lift: Double = switch cardContrast {
        case .subtle: 0.62
        case .balanced: 1.0
        case .elevated: 1.48
        }
        if scheme == .dark {
            switch preset {
            case .system: return Color.white.opacity(min(0.18, 0.07 * lift))
            case .midnight: return Color(.sRGB, red: 0.56, green: 0.72, blue: 1.0, opacity: min(0.19, 0.085 * lift))
            case .obsidian: return Color.white.opacity(min(0.16, 0.065 * lift))
            case .tinted: return effectiveAccent(fallback: fallback).color(in: .dark, forText: false).opacity(min(0.22, 0.11 * lift))
            case .warmPaper: return Color(.sRGB, red: 1.0, green: 0.94, blue: 0.84, opacity: min(0.18, 0.08 * lift))
            case .aurora: return Color.white.opacity(min(0.19, 0.085 * lift))
            }
        } else {
            switch preset {
            case .system: return Color.white.opacity(min(0.86, 0.55 * lift))
            case .midnight: return Color(.sRGB, red: 0.93, green: 0.96, blue: 1.0, opacity: min(0.88, 0.65 * lift))
            case .obsidian: return Color.white.opacity(min(0.85, 0.60 * lift))
            case .tinted: return Color.white.opacity(min(0.84, 0.58 * lift))
            case .warmPaper: return Color(.sRGB, red: 1.0, green: 0.985, blue: 0.955, opacity: min(0.92, 0.70 * lift))
            case .aurora: return Color.white.opacity(min(0.84, 0.58 * lift))
            }
        }
    }

    func cardStroke(scheme: ColorScheme, fallback: CountdownColor, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary.opacity(0.14) }
        let mult: Double = switch cardContrast {
        case .subtle: 0.55
        case .balanced: 1.0
        case .elevated: 1.85
        }
        if scheme == .dark {
            switch preset {
            case .midnight: return Color(.sRGB, red: 0.58, green: 0.75, blue: 1.0, opacity: min(0.32, 0.15 * mult))
            case .tinted: return effectiveAccent(fallback: fallback).color(in: .dark, forText: false).opacity(min(0.36, 0.18 * mult))
            case .warmPaper: return Color(.sRGB, red: 0.96, green: 0.87, blue: 0.74, opacity: min(0.28, 0.14 * mult))
            default: return Color.white.opacity(min(0.28, 0.10 * mult))
            }
        } else {
            switch preset {
            case .tinted: return effectiveAccent(fallback: fallback).color(in: .light, forText: false).opacity(min(0.28, 0.14 * mult))
            case .warmPaper: return Color(.sRGB, red: 0.45, green: 0.34, blue: 0.22, opacity: min(0.22, 0.10 * mult))
            default: return Color.black.opacity(min(0.20, 0.07 * mult))
            }
        }
    }

    func pillFill(scheme: ColorScheme, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary.opacity(0.12) }
        let mult: Double = switch cardContrast {
        case .subtle: 0.78
        case .balanced: 1.0
        case .elevated: 1.35
        }
        return scheme == .dark
            ? Color.white.opacity(min(0.22, 0.11 * mult))
            : Color.black.opacity(min(0.14, 0.065 * mult))
    }

    func dividerColor(scheme: ColorScheme, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary.opacity(0.18) }
        let mult: Double = switch cardContrast {
        case .subtle: 0.75
        case .balanced: 1.0
        case .elevated: 1.45
        }
        return scheme == .dark
            ? Color.white.opacity(min(0.24, 0.12 * mult))
            : Color.black.opacity(min(0.18, 0.09 * mult))
    }

    func holidayColor(scheme: ColorScheme, fallback: CountdownColor, isMonochrome: Bool = false) -> Color {
        if isMonochrome { return .primary }
        switch holidayTone {
        case .red:
            return .red
        case .coral:
            return scheme == .dark
                ? Color(.sRGB, red: 1.0, green: 0.48, blue: 0.45)
                : Color(.sRGB, red: 0.85, green: 0.27, blue: 0.26)
        case .amber:
            return scheme == .dark
                ? Color(.sRGB, red: 0.99, green: 0.76, blue: 0.28)
                : Color(.sRGB, red: 0.78, green: 0.49, blue: 0.04)
        case .accent:
            return accentColor(scheme: scheme, fallback: fallback, isMonochrome: false)
        }
    }

    @ViewBuilder
    func backgroundView(scheme: ColorScheme, fallback: CountdownColor) -> some View {
        let accent = effectiveAccent(fallback: fallback).color(in: scheme, forText: false)
        switch preset {
        case .system:
            if scheme == .dark {
                Color(.sRGB, red: 0.11, green: 0.12, blue: 0.15, opacity: 0.90)
            } else {
                Color(.sRGB, red: 0.96, green: 0.97, blue: 0.99, opacity: 0.94)
            }
        case .midnight:
            if scheme == .dark {
                LinearGradient(
                    colors: [
                        Color(.sRGB, red: 0.06, green: 0.10, blue: 0.20),
                        Color(.sRGB, red: 0.09, green: 0.14, blue: 0.27)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(.sRGB, red: 0.90, green: 0.94, blue: 0.99),
                        Color(.sRGB, red: 0.84, green: 0.90, blue: 0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .obsidian:
            if scheme == .dark {
                Color(.sRGB, red: 0.05, green: 0.055, blue: 0.065)
            } else {
                Color(.sRGB, red: 0.94, green: 0.945, blue: 0.955)
            }
        case .tinted:
            ZStack {
                if scheme == .dark {
                    Color(.sRGB, red: 0.09, green: 0.10, blue: 0.13)
                    LinearGradient(
                        colors: [accent.opacity(0.28), accent.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    Color(.sRGB, red: 0.97, green: 0.975, blue: 0.99)
                    LinearGradient(
                        colors: [accent.opacity(0.18), accent.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        case .warmPaper:
            if scheme == .dark {
                LinearGradient(
                    colors: [
                        Color(.sRGB, red: 0.16, green: 0.14, blue: 0.12),
                        Color(.sRGB, red: 0.12, green: 0.105, blue: 0.095)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(.sRGB, red: 0.985, green: 0.965, blue: 0.93),
                        Color(.sRGB, red: 0.955, green: 0.925, blue: 0.875)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .aurora:
            ZStack {
                if scheme == .dark {
                    Color(.sRGB, red: 0.08, green: 0.09, blue: 0.14)
                    LinearGradient(
                        colors: [
                            accent.opacity(0.32),
                            Color(.sRGB, red: 0.42, green: 0.24, blue: 0.72, opacity: 0.24),
                            Color(.sRGB, red: 0.06, green: 0.56, blue: 0.58, opacity: 0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                } else {
                    Color(.sRGB, red: 0.96, green: 0.97, blue: 0.995)
                    LinearGradient(
                        colors: [
                            accent.opacity(0.20),
                            Color(.sRGB, red: 0.55, green: 0.36, blue: 0.85, opacity: 0.14),
                            Color(.sRGB, red: 0.12, green: 0.68, blue: 0.70, opacity: 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        }
    }
}

struct WidgetSnapshot: Codable, Equatable, Sendable {
    var version: Int = 1
    var generatedAt: Date
    var fa: Bool
    var persianPrimary: Bool
    var secondary: Bool
    var timeZoneID: String
    var countdownColor: CountdownColor
    var darkCountdownCard: Bool
    var darkMonthGrid: Bool
    var showOccasionNames: Bool
    var showReligious: Bool
    var showCultural: Bool
    var showProfessions: Bool
    var showInternational: Bool
    var regions: [String]
    var weatherEnabled: Bool
    var weather: WidgetWeatherData?
    var items: [WidgetAgendaItem]
    var overdue: [WidgetAgendaItem]
    var style: WidgetStyleConfig = .default

    init(
        version: Int = 1,
        generatedAt: Date,
        fa: Bool,
        persianPrimary: Bool,
        secondary: Bool,
        timeZoneID: String,
        countdownColor: CountdownColor,
        darkCountdownCard: Bool,
        darkMonthGrid: Bool,
        showOccasionNames: Bool,
        showReligious: Bool,
        showCultural: Bool,
        showProfessions: Bool,
        showInternational: Bool,
        regions: [String],
        weatherEnabled: Bool,
        weather: WidgetWeatherData?,
        items: [WidgetAgendaItem],
        overdue: [WidgetAgendaItem],
        style: WidgetStyleConfig = .default
    ) {
        self.version = version
        self.generatedAt = generatedAt
        self.fa = fa
        self.persianPrimary = persianPrimary
        self.secondary = secondary
        self.timeZoneID = timeZoneID
        self.countdownColor = countdownColor
        self.darkCountdownCard = darkCountdownCard
        self.darkMonthGrid = darkMonthGrid
        self.showOccasionNames = showOccasionNames
        self.showReligious = showReligious
        self.showCultural = showCultural
        self.showProfessions = showProfessions
        self.showInternational = showInternational
        self.regions = regions
        self.weatherEnabled = weatherEnabled
        self.weather = weather
        self.items = items
        self.overdue = overdue
        self.style = style
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        generatedAt = try c.decode(Date.self, forKey: .generatedAt)
        fa = try c.decode(Bool.self, forKey: .fa)
        persianPrimary = try c.decode(Bool.self, forKey: .persianPrimary)
        secondary = try c.decode(Bool.self, forKey: .secondary)
        timeZoneID = try c.decode(String.self, forKey: .timeZoneID)
        countdownColor = try c.decode(CountdownColor.self, forKey: .countdownColor)
        darkCountdownCard = try c.decode(Bool.self, forKey: .darkCountdownCard)
        darkMonthGrid = try c.decode(Bool.self, forKey: .darkMonthGrid)
        showOccasionNames = try c.decode(Bool.self, forKey: .showOccasionNames)
        showReligious = try c.decode(Bool.self, forKey: .showReligious)
        showCultural = try c.decode(Bool.self, forKey: .showCultural)
        showProfessions = try c.decode(Bool.self, forKey: .showProfessions)
        showInternational = try c.decode(Bool.self, forKey: .showInternational)
        regions = try c.decode([String].self, forKey: .regions)
        weatherEnabled = try c.decode(Bool.self, forKey: .weatherEnabled)
        weather = try c.decodeIfPresent(WidgetWeatherData.self, forKey: .weather)
        items = try c.decode([WidgetAgendaItem].self, forKey: .items)
        overdue = try c.decode([WidgetAgendaItem].self, forKey: .overdue)
        style = try c.decodeIfPresent(WidgetStyleConfig.self, forKey: .style) ?? .default
    }

    var primaryCalendar: Calendar.Identifier { persianPrimary ? .persian : .gregorian }

    var timeZone: TimeZone {
        if timeZoneID != "system", let tz = TimeZone(identifier: timeZoneID) {
            return tz
        }
        return .autoupdatingCurrent
    }

    var regionSet: Set<String> { Set(regions) }

    func shows(_ occasion: Occasion) -> Bool {
        guard showOccasionNames else { return false }
        switch occasion.category {
        case .cultural: return showCultural
        case .religious: return showReligious
        case .professions: return showProfessions
        case .international: return showInternational
        }
    }

    func items(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day }
    }

    func events(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day && $0.kind == .event }
    }

    func tasks(on day: CivilDay) -> [WidgetAgendaItem] {
        items.filter { $0.day == day && $0.kind == .task }
    }

    func hasEvent(on day: CivilDay) -> Bool {
        items.contains { $0.day == day && $0.kind == .event }
    }

    func hasUncheckedTask(on day: CivilDay) -> Bool {
        items.contains { $0.day == day && $0.kind == .task && !$0.done }
    }

    static func fallback(now: Date = Date()) -> WidgetSnapshot {
        let isFa = (Locale.preferredLanguages.first ?? "").hasPrefix("fa")
        return WidgetSnapshot(
            version: 1,
            generatedAt: now,
            fa: isFa,
            persianPrimary: true,
            secondary: true,
            timeZoneID: "system",
            countdownColor: .cobalt,
            darkCountdownCard: false,
            darkMonthGrid: false,
            showOccasionNames: true,
            showReligious: true,
            showCultural: true,
            showProfessions: true,
            showInternational: true,
            regions: Locale.autoupdatingCurrent.region.map { [$0.identifier] } ?? [],
            weatherEnabled: false,
            weather: nil,
            items: [],
            overdue: []
        )
    }
}

struct WidgetSavedCity: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var fa: String
    var en: String
    var tz: String
    var countryEn: String = ""
    var countryFa: String = ""

    var timeZone: TimeZone {
        TimeZone(identifier: tz) ?? .gmt
    }

    func name(fa: Bool) -> String {
        fa && !self.fa.isEmpty ? self.fa : en
    }

    var pickerLabel: String {
        fa.isEmpty || fa == en ? en : "\(en) · \(fa)"
    }

    static let tehran = WidgetSavedCity(id: "tehran-ir", fa: "تهران", en: "Tehran", tz: "Asia/Tehran", countryEn: "Iran", countryFa: "ایران")
    static let london = WidgetSavedCity(id: "london-gb", fa: "لندن", en: "London", tz: "Europe/London", countryEn: "United Kingdom", countryFa: "بریتانیا")
    static let toronto = WidgetSavedCity(id: "toronto-ca", fa: "تورنتو", en: "Toronto", tz: "America/Toronto", countryEn: "Canada", countryFa: "کانادا")

    static let defaultWorldClocks: [WidgetSavedCity] = [.tehran, .london, .toronto]
}

enum WidgetWorldCityCatalog {
    private struct BundledEntry: Decodable {
        let id: String
        let en: String
        let fa: String
        let countryEn: String?
        let countryFa: String?
        let tz: String?
    }

    private static let fallback: [WidgetSavedCity] = [
        .tehran,
        .london,
        .toronto,
        WidgetSavedCity(id: "new-york-us", fa: "نیویورک", en: "New York", tz: "America/New_York", countryEn: "United States", countryFa: "آمریکا"),
        WidgetSavedCity(id: "los-angeles-us", fa: "لس‌آنجلس", en: "Los Angeles", tz: "America/Los_Angeles", countryEn: "United States", countryFa: "آمریکا"),
        WidgetSavedCity(id: "chicago-us", fa: "شیکاگو", en: "Chicago", tz: "America/Chicago", countryEn: "United States", countryFa: "آمریکا"),
        WidgetSavedCity(id: "vancouver-ca", fa: "ونکوور", en: "Vancouver", tz: "America/Vancouver", countryEn: "Canada", countryFa: "کانادا"),
        WidgetSavedCity(id: "dubai-ae", fa: "دبی", en: "Dubai", tz: "Asia/Dubai", countryEn: "United Arab Emirates", countryFa: "امارات"),
        WidgetSavedCity(id: "berlin-de", fa: "برلین", en: "Berlin", tz: "Europe/Berlin", countryEn: "Germany", countryFa: "آلمان"),
        WidgetSavedCity(id: "paris-fr", fa: "پاریس", en: "Paris", tz: "Europe/Paris", countryEn: "France", countryFa: "فرانسه"),
        WidgetSavedCity(id: "amsterdam-nl", fa: "آمستردام", en: "Amsterdam", tz: "Europe/Amsterdam", countryEn: "Netherlands", countryFa: "هلند"),
        WidgetSavedCity(id: "istanbul-tr", fa: "استانبول", en: "Istanbul", tz: "Europe/Istanbul", countryEn: "Turkey", countryFa: "ترکیه"),
        WidgetSavedCity(id: "zurich-ch", fa: "زوریخ", en: "Zurich", tz: "Europe/Zurich", countryEn: "Switzerland", countryFa: "سوئیس"),
        WidgetSavedCity(id: "stockholm-se", fa: "استکهلم", en: "Stockholm", tz: "Europe/Stockholm", countryEn: "Sweden", countryFa: "سوئد"),
        WidgetSavedCity(id: "tokyo-jp", fa: "توکیو", en: "Tokyo", tz: "Asia/Tokyo", countryEn: "Japan", countryFa: "ژاپن"),
        WidgetSavedCity(id: "sydney-au", fa: "سیدنی", en: "Sydney", tz: "Australia/Sydney", countryEn: "Australia", countryFa: "استرالیا")
    ]

    private static let priorityIDs: [String] = [
        "tehran-ir", "london-gb", "toronto-ca", "new-york-us",
        "los-angeles-us", "dubai-ae", "istanbul-tr", "berlin-de",
        "paris-fr", "vancouver-ca", "tokyo-jp", "sydney-au"
    ]

    /// Lazily loaded once from bundled cities.json (~47 KB, <1 ms parse); zero impact on front-face renders.
    static let all: [WidgetSavedCity] = loadBundled()

    private static func loadBundled() -> [WidgetSavedCity] {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "cities", withExtension: "json"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/cities.json")
        ]
        for case let url? in candidates {
            if let data = try? Data(contentsOf: url),
               let entries = try? JSONDecoder().decode([BundledEntry].self, from: data),
               !entries.isEmpty {
                let mapped = entries.compactMap { e -> WidgetSavedCity? in
                    guard let tz = e.tz, !tz.isEmpty, TimeZone(identifier: tz) != nil else { return nil }
                    return WidgetSavedCity(
                        id: e.id,
                        fa: e.fa,
                        en: e.en,
                        tz: tz,
                        countryEn: e.countryEn ?? "",
                        countryFa: e.countryFa ?? ""
                    )
                }
                if !mapped.isEmpty {
                    let byID = Dictionary(uniqueKeysWithValues: mapped.map { ($0.id, $0) })
                    let head = priorityIDs.compactMap { byID[$0] }
                    let headSet = Set(head.map(\.id))
                    let rest = mapped.filter { !headSet.contains($0.id) }
                    return head + rest
                }
            }
        }
        return fallback
    }

    static func city(for value: String) -> WidgetSavedCity? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = all.first(where: { $0.id == trimmed || $0.pickerLabel == trimmed }) { return exact }
        if let byTZ = all.first(where: { $0.tz == trimmed }) { return byTZ }
        let normalized = normalizeSearch(trimmed)
        if !normalized.isEmpty {
            if let byName = all.first(where: {
                normalizeSearch($0.pickerLabel) == normalized
                    || normalizeSearch($0.en) == normalized
                    || normalizeSearch($0.fa) == normalized
            }) {
                return byName
            }
        }
        return nil
    }

    static func normalizeSearch(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = String()
        out.reserveCapacity(folded.count)
        var lastWasSpace = true
        for scalar in folded.unicodeScalars {
            switch scalar.value {
            case 0x0622, 0x0623, 0x0625, 0x0671:
                out.unicodeScalars.append(UnicodeScalar(0x0627)!)
                lastWasSpace = false
            case 0x064A, 0x0649:
                out.unicodeScalars.append(UnicodeScalar(0x06CC)!)
                lastWasSpace = false
            case 0x0643:
                out.unicodeScalars.append(UnicodeScalar(0x06A9)!)
                lastWasSpace = false
            case 0x0629, 0x06C0:
                out.unicodeScalars.append(UnicodeScalar(0x0647)!)
                lastWasSpace = false
            case 0x200C, 0x200D, 0x0640:
                if !lastWasSpace { out.append(" "); lastWasSpace = true }
            default:
                if CharacterSet.alphanumerics.contains(scalar) {
                    out.unicodeScalars.append(scalar)
                    lastWasSpace = false
                } else if !lastWasSpace {
                    out.append(" ")
                    lastWasSpace = true
                }
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    static func search(query: String) -> [WidgetSavedCity] {
        let needle = normalizeSearch(query)
        guard !needle.isEmpty else { return all }
        let compactNeedle = needle.replacingOccurrences(of: " ", with: "")
        var ranked: [(rank: Int, index: Int, city: WidgetSavedCity)] = []
        for (index, city) in all.enumerated() {
            let en = normalizeSearch(city.en)
            let fa = normalizeSearch(city.fa)
            let cEn = normalizeSearch(city.countryEn)
            let cFa = normalizeSearch(city.countryFa)
            let enCompact = en.replacingOccurrences(of: " ", with: "")
            let faCompact = fa.replacingOccurrences(of: " ", with: "")
            if en.hasPrefix(needle) || fa.hasPrefix(needle) || enCompact.hasPrefix(compactNeedle) || faCompact.hasPrefix(compactNeedle) {
                ranked.append((0, index, city))
            } else if en.contains(needle) || fa.contains(needle) || enCompact.contains(compactNeedle) || faCompact.contains(compactNeedle) {
                ranked.append((1, index, city))
            } else if cEn.contains(needle) || cFa.contains(needle) {
                ranked.append((2, index, city))
            }
        }
        return ranked.sorted { a, b in
            a.rank != b.rank ? a.rank < b.rank : a.index < b.index
        }.map(\.city)
    }
}

struct WidgetUIState: Codable, Equatable, Sendable {
    var dayISO: String = ""
    var monthOffset: Int = 0
    var agendaPage: Int = 0
    var monthOffsets: [String: Int] = [:]
    var agendaPages: [String: Int] = [:]

    enum CodingKeys: String, CodingKey {
        case dayISO, monthOffset, agendaPage, monthOffsets, agendaPages
    }

    init(
        dayISO: String = "",
        monthOffset: Int = 0,
        agendaPage: Int = 0,
        monthOffsets: [String: Int] = [:],
        agendaPages: [String: Int] = [:]
    ) {
        self.dayISO = dayISO
        self.monthOffset = monthOffset
        self.agendaPage = agendaPage
        self.monthOffsets = monthOffsets
        self.agendaPages = agendaPages
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayISO = try c.decodeIfPresent(String.self, forKey: .dayISO) ?? ""
        monthOffset = try c.decodeIfPresent(Int.self, forKey: .monthOffset) ?? 0
        agendaPage = try c.decodeIfPresent(Int.self, forKey: .agendaPage) ?? 0
        monthOffsets = try c.decodeIfPresent([String: Int].self, forKey: .monthOffsets) ?? [:]
        agendaPages = try c.decodeIfPresent([String: Int].self, forKey: .agendaPages) ?? [:]
    }

    func monthOffset(for widgetKind: String) -> Int {
        guard !widgetKind.isEmpty else { return monthOffset }
        return monthOffsets[widgetKind] ?? 0
    }

    func agendaPage(for widgetKind: String) -> Int {
        guard !widgetKind.isEmpty else { return agendaPage }
        return agendaPages[widgetKind] ?? 0
    }

    mutating func normalize(for today: CivilDay) {
        if dayISO != today.iso {
            dayISO = today.iso
            monthOffset = 0
            agendaPage = 0
            monthOffsets = [:]
            agendaPages = [:]
        }
    }
}

struct WidgetPendingAction: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case toggleTask
    }
    var kind: Kind
    var itemID: UUID
    var occurrenceDay: CivilDay?
    var rowID: String
    var createdAt: Date
}

enum WidgetSharedStore {
    private static func realUserHomeURL() -> URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func containerURL(override: URL? = nil) -> URL {
        if let override { return override }
        return realUserHomeURL()
            .appendingPathComponent("Library/Application Support/local.jey.DalCalendar", isDirectory: true)
    }

    private static func snapshotURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-snapshot.json")
    }

    private static func uiStateURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-ui-state.json")
    }

    private static func actionsURL(base: URL?) -> URL {
        containerURL(override: base).appendingPathComponent("widget-actions.json")
    }

    static func loadSnapshot(base: URL? = nil) -> WidgetSnapshot {
        let url = snapshotURL(base: base)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .fallback()
        }
        return decoded
    }

    @discardableResult
    static func saveSnapshot(_ snapshot: WidgetSnapshot, base: URL? = nil) -> Bool {
        let url = snapshotURL(base: base)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func loadUIState(for today: CivilDay, base: URL? = nil) -> WidgetUIState {
        let url = uiStateURL(base: base)
        var state: WidgetUIState
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(WidgetUIState.self, from: data) {
            state = decoded
        } else {
            state = WidgetUIState()
        }
        state.normalize(for: today)
        return state
    }

    @discardableResult
    static func saveUIState(_ state: WidgetUIState, base: URL? = nil) -> Bool {
        let url = uiStateURL(base: base)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func loadPendingActions(base: URL? = nil) -> [WidgetPendingAction] {
        let url = actionsURL(base: base)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([WidgetPendingAction].self, from: data) else {
            return []
        }
        return decoded
    }

    static func appendPendingAction(_ action: WidgetPendingAction, base: URL? = nil) {
        var existing = loadPendingActions(base: base)
        existing.append(action)
        let url = actionsURL(base: base)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(existing) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func drainPendingActions(base: URL? = nil) -> [WidgetPendingAction] {
        let pending = loadPendingActions(base: base)
        guard !pending.isEmpty else { return [] }
        let url = actionsURL(base: base)
        try? FileManager.default.removeItem(at: url)
        return pending
    }

    /// Optimistically flips a task in widget-snapshot.json so the widget updates immediately,
    /// queues a pending action for the host app, and broadcasts a distributed notification.
    @discardableResult
    static func toggleTaskOptimistically(itemID: UUID, occurrenceDay: CivilDay?, rowID: String, base: URL? = nil) -> Bool {
        var snapshot = loadSnapshot(base: base)
        var changed = false
        for i in snapshot.items.indices {
            if snapshot.items[i].rowID == rowID || (snapshot.items[i].id == itemID && snapshot.items[i].occurrenceDay == occurrenceDay) {
                snapshot.items[i].done.toggle()
                changed = true
            }
        }
        for i in snapshot.overdue.indices {
            if snapshot.overdue[i].rowID == rowID || (snapshot.overdue[i].id == itemID && snapshot.overdue[i].occurrenceDay == occurrenceDay) {
                snapshot.overdue[i].done.toggle()
                changed = true
            }
        }
        if changed {
            snapshot.overdue.removeAll { $0.done }
            _ = saveSnapshot(snapshot, base: base)
        }
        appendPendingAction(
            WidgetPendingAction(
                kind: .toggleTask,
                itemID: itemID,
                occurrenceDay: occurrenceDay,
                rowID: rowID,
                createdAt: Date()
            ),
            base: base
        )
        DistributedNotificationCenter.default().post(name: WidgetConstants.mutationNotification, object: nil)
        return changed
    }

    static func stepMonthOffset(by delta: Int, today: CivilDay, widgetKind: String = "", base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        if widgetKind.isEmpty {
            ui.monthOffset = max(-12, min(12, ui.monthOffset + delta))
        } else {
            let current = ui.monthOffsets[widgetKind] ?? 0
            ui.monthOffsets[widgetKind] = max(-12, min(12, current + delta))
        }
        _ = saveUIState(ui, base: base)
    }

    static func resetMonthOffset(today: CivilDay, widgetKind: String = "", base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        if widgetKind.isEmpty {
            ui.monthOffset = 0
        } else {
            ui.monthOffsets[widgetKind] = 0
        }
        _ = saveUIState(ui, base: base)
    }

    static func stepAgendaPage(by delta: Int, pageCount: Int, today: CivilDay, widgetKind: String = "", base: URL? = nil) {
        var ui = loadUIState(for: today, base: base)
        let total = max(1, pageCount)
        if widgetKind.isEmpty {
            ui.agendaPage = (ui.agendaPage + delta + total * 10) % total
        } else {
            let current = ui.agendaPages[widgetKind] ?? 0
            ui.agendaPages[widgetKind] = (current + delta + total * 10) % total
        }
        _ = saveUIState(ui, base: base)
    }

    static func reloadAllWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

enum WidgetDeepLink: Equatable {
    case today
    case day(CivilDay)
    case newItem(WidgetItemKind, CivilDay?)
    case convert(CivilDay?)

    var url: URL {
        switch self {
        case .today:
            return URL(string: "\(WidgetConstants.urlScheme)://today")!
        case .day(let day):
            return URL(string: "\(WidgetConstants.urlScheme)://day/\(day.iso)")!
        case .newItem(let kind, let day):
            if let day {
                return URL(string: "\(WidgetConstants.urlScheme)://new?kind=\(kind.rawValue)&day=\(day.iso)")!
            }
            return URL(string: "\(WidgetConstants.urlScheme)://new?kind=\(kind.rawValue)")!
        case .convert(let day):
            if let day {
                return URL(string: "\(WidgetConstants.urlScheme)://convert?day=\(day.iso)")!
            }
            return URL(string: "\(WidgetConstants.urlScheme)://convert")!
        }
    }

    static func parse(_ url: URL) -> WidgetDeepLink? {
        guard url.scheme?.lowercased() == WidgetConstants.urlScheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).compactMap { item in
            item.value.map { (item.name.lowercased(), $0) }
        })
        func parseISO(_ raw: String?) -> CivilDay? {
            guard let raw else { return nil }
            let parts = raw.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            let day = CivilDay(parts[0], parts[1], parts[2])
            return CivilDay(day.noon) == day ? day : nil
        }

        switch host {
        case "today":
            return .today
        case "day":
            let slug = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if let day = parseISO(slug) ?? parseISO(query["day"]) {
                return .day(day)
            }
            return .today
        case "new":
            let kind = query["kind"] == "event" ? WidgetItemKind.event : WidgetItemKind.task
            return .newItem(kind, parseISO(query["day"]))
        case "convert":
            return .convert(parseISO(query["day"]))
        default:
            return .today
        }
    }
}

#if !DAL_WIDGET_EXTENSION
@MainActor
enum WidgetSnapshotSync {
    static func build(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?,
        now: Date = Date()
    ) -> WidgetSnapshot {
        let zone = options.zone
        let today = options.today
        let startDay = today.adding(-35)
        let endDay = today.adding(70)
        let fa = options.fa

        var collected: [WidgetAgendaItem] = []
        var cursor = startDay
        while cursor <= endDay {
            let dayItems = agenda.on(cursor, zone)
            for item in dayItems {
                if !options.widgetShowCompletedTasks && item.kind == .task && item.done {
                    continue
                }
                let source: String
                if let apple = item.apple {
                    source = WidgetAgendaItem.sanitizedSourceLabel(apple.calendarTitle)
                } else {
                    source = fa ? "محلی" : "Local"
                }
                collected.append(
                    WidgetAgendaItem(
                        id: item.id,
                        rowID: item.rowID,
                        kind: item.kind == .event ? .event : .task,
                        title: item.title,
                        day: cursor,
                        occurrenceDay: item.occurrenceDay,
                        start: item.start,
                        duration: item.apple?.duration,
                        done: item.done,
                        colorHex: item.apple?.colorHex,
                        sourceLabel: source,
                        isApple: item.apple != nil
                    )
                )
            }
            cursor = cursor.adding(1)
        }

        let overdueItems = agenda.overdue(before: today, zone: zone).map { item -> WidgetAgendaItem in
            let source: String
            if let apple = item.apple {
                source = WidgetAgendaItem.sanitizedSourceLabel(apple.calendarTitle)
            } else {
                source = fa ? "محلی" : "Local"
            }
            return WidgetAgendaItem(
                id: item.id,
                rowID: item.rowID,
                kind: .task,
                title: item.title,
                day: item.date,
                occurrenceDay: item.occurrenceDay,
                start: item.start,
                duration: item.apple?.duration,
                done: item.done,
                colorHex: item.apple?.colorHex,
                sourceLabel: source,
                isApple: item.apple != nil
            )
        }

        let weatherData: WidgetWeatherData?
        if options.weatherEnabled && options.widgetShowWeather, let ws = weatherSnapshot {
            weatherData = WidgetWeatherData(
                temperatureCelsius: ws.temperatureCelsius,
                conditionRaw: ws.condition.rawValue,
                cityFa: options.weatherCity.fa,
                cityEn: options.weatherCity.en,
                useFahrenheit: options.weatherUnit == .fahrenheit,
                fetchedAt: ws.fetchedAt
            )
        } else {
            weatherData = nil
        }

        return WidgetSnapshot(
            version: 1,
            generatedAt: now,
            fa: fa,
            persianPrimary: options.persianPrimary,
            secondary: options.widgetShowSecondaryDates,
            timeZoneID: options.timeZoneID,
            countdownColor: options.countdownColor,
            darkCountdownCard: options.darkCountdownCard,
            darkMonthGrid: options.darkMonthGrid,
            showOccasionNames: options.names,
            showReligious: options.religious,
            showCultural: options.cultural,
            showProfessions: options.professions,
            showInternational: options.international,
            regions: Array(options.regions).sorted(),
            weatherEnabled: options.weatherEnabled && options.widgetShowWeather,
            weather: weatherData,
            items: collected,
            overdue: overdueItems,
            style: options.widgetStyle
        )
    }

    static func publish(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?,
        base: URL? = nil,
        reload: Bool = true
    ) {
        guard !options.checkpoint else { return }
        let snapshot = build(options: options, agenda: agenda, weatherSnapshot: weatherSnapshot)
        if WidgetSharedStore.saveSnapshot(snapshot, base: base), reload {
            WidgetSharedStore.reloadAllWidgets()
        }
    }

    enum ExtensionSyncAction: Equatable {
        case none
        case registerOnly
        case hardReloadAfterUpgrade
    }

    static func extensionSyncAction(previousBuild: String?, currentBuild: String) -> ExtensionSyncAction {
        guard !currentBuild.isEmpty else { return .none }
        guard let previousBuild, !previousBuild.isEmpty else { return .registerOnly }
        return previousBuild == currentBuild ? .none : .hardReloadAfterUpgrade
    }

    /// Ensures the embedded WidgetKit extension is registered on first launch and
    /// clears stale suspended `.appex` processes + LaunchServices cache after app updates
    /// (preventing macOS `Bundle version did not match` reload failures).
    static func reconcileExtensionAfterLaunch(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?
    ) {
        guard !options.checkpoint else { return }
        publish(options: options, agenda: agenda, weatherSnapshot: weatherSnapshot, reload: false)

        let defaultsKey = "lastWidgetExtensionBuild"
        let currentBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let previousBuild = UserDefaults.standard.string(forKey: defaultsKey)
        let action = extensionSyncAction(previousBuild: previousBuild, currentBuild: currentBuild)

        if !currentBuild.isEmpty && previousBuild != currentBuild {
            UserDefaults.standard.set(currentBuild, forKey: defaultsKey)
        }

        switch action {
        case .none:
            WidgetSharedStore.reloadAllWidgets()
        case .registerOnly:
            refreshExtensionHost(terminateExtension: false, restartNotificationCenter: false) {
                WidgetSharedStore.reloadAllWidgets()
            }
        case .hardReloadAfterUpgrade:
            refreshExtensionHost(terminateExtension: true, restartNotificationCenter: true) {
                WidgetSharedStore.reloadAllWidgets()
            }
        }
    }

    /// Publishes a fresh snapshot and forces macOS to respawn the widget extension from
    /// the currently installed bundle before reloading all timelines.
    static func forceRefreshWidgets(
        options: Options,
        agenda: Agenda,
        weatherSnapshot: WeatherSnapshot?,
        completion: (@MainActor () -> Void)? = nil
    ) {
        guard !options.checkpoint else {
            completion?()
            return
        }
        publish(options: options, agenda: agenda, weatherSnapshot: weatherSnapshot, reload: false)
        refreshExtensionHost(terminateExtension: true, restartNotificationCenter: true) {
            WidgetSharedStore.reloadAllWidgets()
            completion?()
        }
    }

    private static func refreshExtensionHost(
        terminateExtension: Bool,
        restartNotificationCenter: Bool,
        completion: @escaping @MainActor () -> Void
    ) {
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else {
            completion()
            return
        }
        let appexURL = Bundle.main.builtInPlugInsURL?.appendingPathComponent("DalCalendarWidget.appex")
        let appexPath = appexURL?.path
        let hasAppex = appexPath.map { FileManager.default.fileExists(atPath: $0) } ?? false

        if terminateExtension {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: "local.jey.PersianCalendar.Widget") {
                running.forceTerminate()
            }
        }

        DispatchQueue.global(qos: .userInitiated).async {
            if terminateExtension {
                runQuietTool("/usr/bin/pkill", ["-x", "DalCalendarWidget"])
            }
            if hasAppex, let appexPath {
                runQuietTool("/usr/bin/pluginkit", ["-a", appexPath])
            }
            // Non-recursive registration keeps DalCalendarWidget.appex attached so
            // linkd indexes Metadata.appintents (recursive lsregister -R can purge it).
            LSRegisterURL(appURL as CFURL, true)
            if restartNotificationCenter {
                runQuietTool("/usr/bin/killall", ["NotificationCenter"])
                Thread.sleep(forTimeInterval: 0.4)
            }
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    nonisolated private static func runQuietTool(_ path: String, _ arguments: [String]) {
        guard FileManager.default.isExecutableFile(atPath: path) else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.standardOutput = Pipe()
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
        } catch {
            // Best-effort helper; ignore if tool is unavailable.
        }
    }

    @discardableResult
    static func applyPendingActions(to agenda: Agenda, options: Options, base: URL? = nil) -> Int {
        let actions = WidgetSharedStore.drainPendingActions(base: base)
        guard !actions.isEmpty else { return 0 }
        let zone = options.zone
        var applied = 0

        for action in actions {
            switch action.kind {
            case .toggleTask:
                if let target = findItem(for: action, in: agenda, zone: zone, today: options.today) {
                    agenda.toggleDone(target)
                    applied += 1
                }
            }
        }
        return applied
    }

    private static func findItem(
        for action: WidgetPendingAction,
        in agenda: Agenda,
        zone: TimeZone,
        today: CivilDay
    ) -> AgendaItem? {
        if let day = action.occurrenceDay {
            if let match = agenda.instances(day, zone).first(where: { $0.id == action.itemID || $0.rowID == action.rowID }) {
                return match
            }
        }
        if let local = agenda.items.first(where: { $0.id == action.itemID }) {
            if let day = action.occurrenceDay, let occ = local.occurrence(on: day, defaultSkip: agenda.defaultSkip) {
                return occ
            }
            return local
        }
        if let external = agenda.externalItems.first(where: { $0.id == action.itemID || $0.rowID == action.rowID }) {
            return external
        }
        return agenda.overdue(before: today, zone: zone).first { $0.id == action.itemID || $0.rowID == action.rowID }
    }
}
#endif
