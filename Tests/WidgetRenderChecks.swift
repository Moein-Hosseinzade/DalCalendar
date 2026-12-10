import AppKit
import Foundation
import SwiftUI
import WidgetKit

@main
@MainActor
struct WidgetRenderChecks {
    static func main() {
        let crossedMonthOnly = CommandLine.arguments.contains("--widget-31-only")
        let today = CivilDay(2026, 12, 1)
        let zone = TimeZone(identifier: "Asia/Tehran")!
        let cal = CivilDay.calendar(.gregorian, zone)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 14, minute: 18))!
        func at(_ h: Int, _ m: Int, day: CivilDay = today) -> Date {
            cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: h, minute: m))!
        }

        let longFa = "جلسه بسیار طولانی هماهنگی تیم طراحی و بررسی کامل تمام ویجت‌های دسکتاپ مک برای نسخه ۱.۸ با متن اضافه جهت تست برش دقیق بدون تداخل"
        let longEn = "Extremely long English event and task title designed to verify single-line tail truncation with zero overlap against trailing metadata badges"

        for fa in [true, false] {
            let titleA = fa ? longFa : longEn
            var items: [WidgetAgendaItem] = [
                WidgetAgendaItem(
                    id: UUID(), rowID: "e0", kind: .event, title: titleA,
                    day: today, occurrenceDay: nil, start: nil, duration: nil,
                    done: false, colorHex: 0x0087FF, sourceLabel: fa ? "تقویم کاری گوگل" : "Work Calendar (Google)", isApple: true
                ),
                WidgetAgendaItem(
                    id: UUID(), rowID: "e1", kind: .event, title: titleA,
                    day: today, occurrenceDay: nil, start: at(15, 0), duration: 3600,
                    done: false, colorHex: 0x10B981, sourceLabel: fa ? "کاری" : "Work", isApple: true
                ),
                WidgetAgendaItem(
                    id: UUID(), rowID: "e2", kind: .event, title: titleA,
                    day: today, occurrenceDay: nil, start: at(18, 30), duration: 3600,
                    done: false, colorHex: 0x8B5CF6, sourceLabel: "iCloud", isApple: true
                )
            ]
            for i in 1...8 {
                items.append(
                    WidgetAgendaItem(
                        id: UUID(), rowID: "t\(i)", kind: .task, title: "\(i). \(titleA)",
                        day: today, occurrenceDay: nil, start: nil, duration: nil,
                        done: i == 8, colorHex: nil, sourceLabel: fa ? "یادآور مک" : "Reminders", isApple: i % 2 == 0
                    )
                )
            }
            items.append(
                WidgetAgendaItem(
                    id: UUID(), rowID: "tom1", kind: .event, title: titleA,
                    day: today.adding(1), occurrenceDay: nil, start: at(9, 0, day: today.adding(1)), duration: 3600,
                    done: false, colorHex: 0x8B5CF6, sourceLabel: "iCloud", isApple: true
                )
            )

            let overdue = [
                WidgetAgendaItem(
                    id: UUID(), rowID: "ov1", kind: .task, title: titleA,
                    day: today.adding(-2), occurrenceDay: nil, start: nil, duration: nil,
                    done: false, colorHex: nil, sourceLabel: fa ? "محلی" : "Local", isApple: false
                ),
                WidgetAgendaItem(
                    id: UUID(), rowID: "ov2", kind: .task, title: titleA,
                    day: today.adding(-4), occurrenceDay: nil, start: nil, duration: nil,
                    done: false, colorHex: nil, sourceLabel: fa ? "یادآور" : "Reminders", isApple: true
                )
            ]

            let snap = WidgetSnapshot(
                version: 1,
                generatedAt: now,
                fa: fa,
                persianPrimary: fa,
                secondary: true,
                timeZoneID: "Asia/Tehran",
                countdownColor: .cobalt,
                darkCountdownCard: false,
                darkMonthGrid: false,
                showOccasionNames: true,
                showReligious: true,
                showCultural: true,
                showProfessions: true,
                showInternational: true,
                regions: ["US", "CA"],
                weatherEnabled: true,
                weather: WidgetWeatherData(
                    temperatureCelsius: 12,
                    conditionRaw: "clearDay",
                    cityFa: "تهران",
                    cityEn: "Tehran",
                    useFahrenheit: false,
                    fetchedAt: now
                ),
                items: items,
                overdue: overdue
            )
            let entry = DalWidgetEntry(date: now, snapshot: snap, uiState: WidgetUIState(dayISO: today.iso, monthOffset: 0, agendaPage: 0))

            checkCrossedMonthWidget(entry)
            if crossedMonthOnly { continue }

            let specs: [(String, CGSize, AnyView)] = [
                ("01", CGSize(width: 164, height: 164), AnyView(TodayGlassTileView(entry: entry))),
                ("02", CGSize(width: 164, height: 164), AnyView(NowruzCountdownRingView(entry: entry))),
                ("03", CGSize(width: 164, height: 164), AnyView(DualDateFlipWeatherView(entry: entry))),
                ("04", CGSize(width: 344, height: 164), AnyView(TodayAgendaSplitView(entry: entry))),
                ("05", CGSize(width: 344, height: 164), AnyView(CompactMonthMiniGridView(entry: entry))),
                ("06", CGSize(width: 344, height: 164), AnyView(UpNextNowruzStripView(entry: entry))),
                ("07", CGSize(width: 344, height: 164), AnyView(HolidaysHorizonView(entry: entry))),
                ("08", CGSize(width: 344, height: 344), AnyView(FullDualCalendarMonthlyView(entry: entry))),
                ("09", CGSize(width: 344, height: 344), AnyView(AgendaCommandCenterView(entry: entry))),
                ("10", CGSize(width: 704, height: 344), AnyView(PanoramicDesktopBoardView(entry: entry))),
                ("11", CGSize(width: 164, height: 164), AnyView(TearOffCalendarPosterView(entry: entry))),
                ("12", CGSize(width: 164, height: 164), AnyView(FocusedTaskChecklistView(entry: entry))),
                ("13", CGSize(width: 164, height: 164), AnyView(WeatherDualTimeTileView(entry: entry))),
                ("14", CGSize(width: 344, height: 164), AnyView(WeekStripAgendaView(entry: entry))),
                ("15", CGSize(width: 344, height: 164), AnyView(WorldClocksDualBarView(entry: entry))),
                ("16", CGSize(width: 344, height: 164), AnyView(PersianSeasonsMilestonesView(entry: entry))),
                ("17", CGSize(width: 344, height: 164), AnyView(QuickActionsOverdueRadarView(entry: entry))),
                ("18", CGSize(width: 344, height: 344), AnyView(DualMonthPlannerView(entry: entry))),
                ("19", CGSize(width: 344, height: 344), AnyView(DailyTimeBlockingView(entry: entry))),
                ("20", CGSize(width: 704, height: 344), AnyView(YearGlancePaginatedBoardView(entry: entry))),
                ("21", CGSize(width: 164, height: 164), AnyView(MiniMonthGridSmallView(entry: entry))),
                ("22", CGSize(width: 164, height: 164), AnyView(NextEventSpotlightSmallView(entry: entry))),
                ("23", CGSize(width: 164, height: 164), AnyView(HolidayCountdownSmallView(entry: entry))),
                ("24", CGSize(width: 164, height: 164), AnyView(AnalogClockSmallView(entry: entry))),
                ("25", CGSize(width: 164, height: 164), AnyView(QuickLaunchpadSmallView(entry: entry))),
                ("26", CGSize(width: 164, height: 164), AnyView(SeasonsWheelSmallView(entry: entry))),
                ("27", CGSize(width: 164, height: 164), AnyView(TriCalendarSmallView(entry: entry))),
                ("28", CGSize(width: 164, height: 164), AnyView(OverdueRadarSmallView(entry: entry))),
                ("29", CGSize(width: 164, height: 164), AnyView(YearMatrixSmallView(entry: entry))),
                ("30", CGSize(width: 164, height: 164), AnyView(WeatherDaySmallView(entry: entry)))
            ]

            for (name, size, view) in specs {
                let framed = view
                    .frame(width: size.width, height: size.height)
                    .clipped()
                let renderer = ImageRenderer(content: framed)
                renderer.scale = 1.0
                guard let cg = renderer.cgImage else {
                    fatalError("Widget \(name) (fa=\(fa)) failed to render")
                }
                precondition(cg.width == Int(size.width) && cg.height == Int(size.height),
                             "Widget \(name) (fa=\(fa)) rendered \(cg.width)x\(cg.height), expected \(Int(size.width))x\(Int(size.height))")
            }
        }
        if crossedMonthOnly {
            print("Widget #31 checks passed in English/Gregorian and Persian/Solar Hijri.")
            return
        }
        // Verify Gregorian & Persian season / milestone behavior for Widgets #16 and #26
        let dec10 = CivilDay(2026, 12, 10)
        let gregDec = WidgetDateHelper.season(for: dec10, primary: .gregorian, fa: false)
        precondition(gregDec.currentName == "Autumn" && gregDec.yearNumber == 2026
                     && gregDec.dayInSeason == 80 && gregDec.seasonLength == 90
                     && gregDec.yearPercent == 94,
                     "Gregorian Dec 10 season mismatch: \(gregDec)")
        let gregMilestones = WidgetDateHelper.nextMilestones(from: dec10, primary: .gregorian, regions: [], showSecondary: true, fa: false)
        precondition(gregMilestones.count == 2
                     && gregMilestones[0].title == "Winter Solstice" && gregMilestones[0].daysAway == 11
                     && gregMilestones[1].title == "Christmas Day" && gregMilestones[1].daysAway == 15
                     && gregMilestones[0].dateLabel.hasPrefix("Dec 21 · "),
                     "Gregorian milestones mismatch: \(gregMilestones)")
        let gregNoSec = WidgetDateHelper.nextMilestones(from: dec10, primary: .gregorian, regions: [], showSecondary: false, fa: false)
        precondition(gregNoSec.first?.dateLabel == "Dec 21", "Secondary date should be omitted when showSecondary=false")
        let jan15 = CivilDay(2026, 1, 15)
        let gregJan = WidgetDateHelper.season(for: jan15, primary: .gregorian, fa: false)
        precondition(gregJan.currentName == "Winter" && gregJan.segments[0].fraction == 0 && gregJan.segments[3].active,
                     "Gregorian Jan 15 season segments mismatch: \(gregJan)")
        let gregSnap = WidgetSnapshot(
            version: 1,
            generatedAt: now,
            fa: false,
            persianPrimary: false,
            secondary: true,
            timeZoneID: "Asia/Tehran",
            countdownColor: .cobalt,
            darkCountdownCard: false,
            darkMonthGrid: false,
            showOccasionNames: true,
            showReligious: true,
            showCultural: true,
            showProfessions: true,
            showInternational: true,
            regions: ["US"],
            weatherEnabled: false,
            weather: nil,
            items: [],
            overdue: []
        )
        let gregEntry = DalWidgetEntry(
            date: now,
            snapshot: gregSnap,
            uiState: WidgetUIState(dayISO: dec10.iso, monthOffset: 0, agendaPage: 0)
        )
        for (name, view) in [
            ("16-greg", AnyView(PersianSeasonsMilestonesView(entry: gregEntry))),
            ("26-greg", AnyView(SeasonsWheelSmallView(entry: gregEntry)))
        ] {
            let size = name == "16-greg" ? CGSize(width: 344, height: 164) : CGSize(width: 164, height: 164)
            let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).clipped())
            renderer.scale = 1.0
            guard renderer.cgImage != nil else { fatalError("Gregorian widget \(name) failed to render") }
        }

        // Verify minute-level timeline cadence for live clock widgets (#13, #15, #19, #24)
        let torontoZone = WidgetSavedCity.toronto.timeZone
        let sampleClockNow = CivilDay.calendar(.gregorian, torontoZone)
            .date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 8, minute: 55, second: 18))!
        let clockTimeline = DalWidgetTimelineBuilder.build(
            now: sampleClockNow,
            periodicMinutes: 1,
            maxPeriodicEntries: 60,
            worldClockCities: WidgetSavedCity.defaultWorldClocks
        )
        precondition(clockTimeline.entries.count >= 60, "Minute timeline should pre-populate 60 minute entries")
        precondition(WidgetDateHelper.clockString(clockTimeline.entries[0].date, zone: torontoZone, fa: false) == "08:55",
                     "Initial entry should show exact minute 08:55")
        precondition(WidgetDateHelper.clockString(clockTimeline.entries[1].date, zone: torontoZone, fa: false) == "08:56",
                     "Second entry should advance cleanly to 08:56")

        print("WidgetRenderChecks passed (all 31 widgets rendered in FA & EN)")
    }

    static func checkCrossedMonthWidget(_ sample: DalWidgetEntry) {
        let monthStart = sample.today.monthStart(sample.primary)
        let size = 344
        let header = CGRect(x: 0, y: 0, width: size, height: 44)
        let grid = CGRect(x: 0, y: 100, width: size, height: size - 100)

        func render(_ view: some View) -> CGImage {
            let renderer = ImageRenderer(content: view
                .frame(width: CGFloat(size), height: CGFloat(size))
                .clipped()
                .environment(\.colorScheme, .light))
            renderer.scale = 1
            guard let image = renderer.cgImage, image.width == size, image.height == size else {
                fatalError("Expected a \(size)×\(size) large widget render, fa=\(sample.fa)")
            }
            return image
        }

        func pixels(_ image: CGImage, in rect: CGRect) -> Data {
            guard let cropped = image.cropping(to: rect),
                  let data = NSBitmapImageRep(cgImage: cropped).representation(using: .png, properties: [:]) else {
                fatalError("Could not read widget render region \(rect)")
            }
            return data
        }

        for day in [monthStart, monthStart.adding(14)] {
            let entry = DalWidgetEntry(
                date: day.noon,
                snapshot: sample.snapshot,
                uiState: WidgetUIState(dayISO: day.iso, monthOffset: 0, agendaPage: 0)
            )
            let standard = render(FullDualCalendarMonthlyView(entry: entry))
            let crossed = render(FullDualCalendarMonthlyCrossedView(entry: entry))
            precondition(pixels(crossed, in: header) != pixels(standard, in: header),
                         "Widget #31 should render the extra header control on \(day.iso), fa=\(entry.fa)")
            let gridMatches = pixels(crossed, in: grid) == pixels(standard, in: grid)
            if day == monthStart {
                precondition(gridMatches, "Widget #31 should show no crosses on the first day, fa=\(entry.fa)")
            } else {
                precondition(!gridMatches, "Widget #31 should cross passed days by mid-month, fa=\(entry.fa)")
            }
        }
    }
}
