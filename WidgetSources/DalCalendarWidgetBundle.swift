import SwiftUI
import WidgetKit

// MARK: - 20 Distinct DalCalendar macOS Widgets (grouped in 2 nested WidgetBundles)

struct DalWidget01_TodayGlass: Widget {
    let kind = "DalCalendarWidget01_TodayGlass"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { TodayGlassTileView(entry: $0) }
            .configurationDisplayName("1. Today Glass Tile")
            .description("Dual Persian/Gregorian today badge with event and task counts.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct DalWidget02_NowruzRing: Widget {
    let kind = "DalCalendarWidget02_NowruzRing"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { NowruzCountdownRingView(entry: $0) }
            .configurationDisplayName("2. Nowruz Countdown Ring")
            .description("Circular year-progress gauge counting down to Nowruz or Jan 1.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct DalWidget03_DualDateFlip: Widget {
    let kind = "DalCalendarWidget03_DualDateFlip"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { DualDateFlipWeatherView(entry: $0) }
            .configurationDisplayName("3. Dual-Date Flip + Weather")
            .description("Stacked Persian and Gregorian cards with weather and timezone offset.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct DalWidget04_TodayAgendaSplit: Widget {
    let kind = "DalCalendarWidget04_TodayAgendaSplit"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { TodayAgendaSplitView(entry: $0) }
            .configurationDisplayName("4. Today + Live Agenda Split")
            .description("Today’s dual date paired with your sorted events and checkable tasks.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget05_CompactMonthGrid: Widget {
    let kind = WidgetKindID.compactMonthGrid
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { CompactMonthMiniGridView(entry: $0) }
            .configurationDisplayName("5. Compact Month Mini-Grid")
            .description("Interactive month grid with day+month+year header and Nowruz bar.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget06_UpNextNowruz: Widget {
    let kind = "DalCalendarWidget06_UpNextNowruz"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider(periodicMinutes: 15)) { UpNextNowruzStripView(entry: $0) }
            .configurationDisplayName("6. Up Next & Nowruz Strip")
            .description("Frosted year countdown bar, next timed event card, and top task.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget07_HolidaysHorizon: Widget {
    let kind = "DalCalendarWidget07_HolidaysHorizon"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { HolidaysHorizonView(entry: $0) }
            .configurationDisplayName("7. Holidays & Observances")
            .description("Upcoming Iranian solar/lunar holidays and regional observances.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget08_FullMonthlyGlass: Widget {
    let kind = "DalCalendarWidget08_FullMonthlyGlass"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { FullDualCalendarMonthlyView(entry: $0) }
            .configurationDisplayName("8. Full Dual-Calendar Month")
            .description("Full-height dual-calendar monthly grid with weather and Nowruz bar.")
            .supportedFamilies([.systemLarge])
            .contentMarginsDisabled()
    }
}

struct DalWidget09_AgendaCommandCenter: Widget {
    let kind = WidgetKindID.agendaCommandCenter
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { AgendaCommandCenterView(entry: $0) }
            .configurationDisplayName("9. Agenda Command Center")
            .description("Today, Overdue, and Tomorrow agenda with quick actions.")
            .supportedFamilies([.systemLarge])
            .contentMarginsDisabled()
    }
}

struct DalWidget10_PanoramicBoard: Widget {
    let kind = WidgetKindID.panoramicBoard
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { PanoramicDesktopBoardView(entry: $0) }
            .configurationDisplayName("10. Panoramic Studio Board")
            .description("Widescreen desktop board with full month grid, agenda, weather, and holidays.")
            .supportedFamilies([.systemExtraLarge])
            .contentMarginsDisabled()
    }
}

struct DalWidget11_TearOffPoster: Widget {
    let kind = "DalCalendarWidget11_TearOffPoster"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { TearOffCalendarPosterView(entry: $0) }
            .configurationDisplayName("11. Tear-Off Calendar Poster")
            .description("Classic Iranian tear-off desk calendar with bold typography.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct DalWidget12_FocusedChecklist: Widget {
    let kind = "DalCalendarWidget12_FocusedChecklist"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { FocusedTaskChecklistView(entry: $0) }
            .configurationDisplayName("12. Focused Task Checklist")
            .description("Interactive today’s task checklist with quick + New Task button.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct DalWidget13_WeatherDualTime: Widget {
    let kind = WidgetKindID.weatherDualTime
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: DualTimeWidgetConfigurationIntent.self, provider: DualTimeWidgetProvider()) {
            WeatherDualTimeTileView(entry: $0)
        }
        .configurationDisplayName("13. Weather & Dual-Time Tile")
        .description("Live weather paired with local time and a configurable city clock (right-click → Edit Widget).")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct DalWidget14_WeekStripAgenda: Widget {
    let kind = "DalCalendarWidget14_WeekStripAgenda"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { WeekStripAgendaView(entry: $0) }
            .configurationDisplayName("14. 7-Day Week Strip + Agenda")
            .description("Current week strip with activity dots and today’s agenda below.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget15_WorldClocksBar: Widget {
    let kind = WidgetKindID.worldClocksBar
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WorldClocksWidgetConfigurationIntent.self, provider: WorldClocksWidgetProvider()) {
            WorldClocksDualBarView(entry: $0)
        }
        .configurationDisplayName("15. World Clocks & Dual Date")
        .description("Three configurable world city clocks with dual date (right-click → Edit Widget).")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

struct DalWidget16_PersianSeasons: Widget {
    let kind = "DalCalendarWidget16_PersianSeasons"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { PersianSeasonsMilestonesView(entry: $0) }
            .configurationDisplayName("16. Seasons & Solar Milestones")
            .description("4-season Solar Hijri progress tracker with Yalda and Nowruz countdowns.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget17_QuickActionsOverdue: Widget {
    let kind = "DalCalendarWidget17_QuickActionsOverdue"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { QuickActionsOverdueRadarView(entry: $0) }
            .configurationDisplayName("17. Quick Actions & Overdue")
            .description("2×2 instant deep-link launcher paired with overdue task triage.")
            .supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct DalWidget18_DualMonthPlanner: Widget {
    let kind = "DalCalendarWidget18_DualMonthPlanner"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { DualMonthPlannerView(entry: $0) }
            .configurationDisplayName("18. Dual-Month 60-Day Planner")
            .description("Current and next months stacked cleanly for 60-day planning.")
            .supportedFamilies([.systemLarge])
            .contentMarginsDisabled()
    }
}

struct DalWidget19_TimeBlocking: Widget {
    let kind = "DalCalendarWidget19_TimeBlocking"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider(periodicMinutes: 15)) { DailyTimeBlockingView(entry: $0) }
            .configurationDisplayName("19. Daily Time-Blocking")
            .description("Visual hourly event blocks with live time line and bottom tasks.")
            .supportedFamilies([.systemLarge])
            .contentMarginsDisabled()
    }
}

struct DalWidget20_YearGlanceBoard: Widget {
    let kind = WidgetKindID.yearGlanceBoard
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DalWidgetProvider()) { YearGlancePaginatedBoardView(entry: $0) }
            .configurationDisplayName("20. Year-at-a-Glance Board")
            .description("12-month Persian year progress map with 6-item paginated agenda.")
            .supportedFamilies([.systemExtraLarge])
            .contentMarginsDisabled()
    }
}

struct DalCalendarPrimaryWidgetBundle: WidgetBundle {
    var body: some Widget {
        DalWidget01_TodayGlass()
        DalWidget02_NowruzRing()
        DalWidget03_DualDateFlip()
        DalWidget04_TodayAgendaSplit()
        DalWidget05_CompactMonthGrid()
        DalWidget06_UpNextNowruz()
        DalWidget07_HolidaysHorizon()
        DalWidget08_FullMonthlyGlass()
        DalWidget09_AgendaCommandCenter()
        DalWidget10_PanoramicBoard()
    }
}

struct DalCalendarExtendedWidgetBundle: WidgetBundle {
    var body: some Widget {
        DalWidget11_TearOffPoster()
        DalWidget12_FocusedChecklist()
        DalWidget13_WeatherDualTime()
        DalWidget14_WeekStripAgenda()
        DalWidget15_WorldClocksBar()
        DalWidget16_PersianSeasons()
        DalWidget17_QuickActionsOverdue()
        DalWidget18_DualMonthPlanner()
        DalWidget19_TimeBlocking()
        DalWidget20_YearGlanceBoard()
    }
}

@main
struct DalCalendarWidgetBundle: WidgetBundle {
    var body: some Widget {
        DalCalendarPrimaryWidgetBundle().body
        DalCalendarExtendedWidgetBundle().body
    }
}
