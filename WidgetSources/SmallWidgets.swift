import AppIntents
import SwiftUI
import WidgetKit

// MARK: - #1 Today Glass Tile (.systemSmall)
struct TodayGlassTileView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 15) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let eventsCount = entry.snapshot.events(on: today).count
            let tasksCount = entry.snapshot.tasks(on: today).filter { !$0.done }.count
            let hasOccasion = WidgetDateHelper.firstOccasionText(today, snapshot: entry.snapshot) != nil
                || WidgetDateHelper.isDayHoliday(today, snapshot: entry.snapshot)
            let weather = entry.snapshot.style.showWeather ? entry.snapshot.weather : nil

            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    HStack(spacing: 5) {
                        Text(WidgetDateHelper.weekdayName(today, fa: fa))
                            .font(WidgetFont.bold(10.5))
                            .foregroundStyle(theme.accent)
                            .widgetAccentable()
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if hasOccasion && weather != nil {
                            Circle()
                                .fill(theme.holiday)
                                .frame(width: 6, height: 6)
                        }
                    }
                    Spacer(minLength: 4)
                    if let weather {
                        HStack(spacing: 3.5) {
                            Image(systemName: weather.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.isMonochrome ? Color.primary : Color.orange)
                            Text(weather.shortTemperature(persian: fa))
                                .font(WidgetFont.bold(10))
                                .monospacedDigit()
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    } else if hasOccasion {
                        Circle()
                            .fill(theme.holiday)
                            .frame(width: 6.5, height: 6.5)
                    }
                }

                Spacer(minLength: 2)

                ZStack {
                    Circle()
                        .fill(theme.accentBar.opacity(theme.scheme == .dark ? 0.16 : 0.12))
                        .frame(width: 58, height: 58)
                        .blur(radius: 7)
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: theme.scheme == .dark
                                    ? [theme.accentBar.opacity(0.32), theme.accentBar.opacity(0.10)]
                                    : [theme.accentBar.opacity(0.20), theme.accentBar.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(theme.scheme == .dark ? 0.42 : 0.75),
                                            theme.accentBar.opacity(0.55),
                                            Color.white.opacity(theme.scheme == .dark ? 0.08 : 0.20)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.25
                                )
                        )
                        .frame(width: 50, height: 50)
                        .widgetAccentable()
                    Text(WidgetDateHelper.dayString(today, kind: primary, fa: fa))
                        .font(WidgetFont.bold(27))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Text(WidgetDateHelper.monthYearTitle(today, kind: primary))
                    .font(WidgetFont.bold(11))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.top, 3)

                if entry.snapshot.secondary && entry.snapshot.style.showSecondaryDates {
                    Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                        .font(WidgetFont.regular(9))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                }

                Spacer(minLength: 3)

                Divider().overlay(theme.divider)

                HStack {
                    HStack(spacing: 4) {
                        Circle().fill(theme.eventDot).frame(width: 5, height: 5)
                        Text(countText(eventsCount, faUnit: "رویداد", enUnit: "event", fa: fa))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Circle().fill(theme.taskDot).frame(width: 5, height: 5)
                        Text(countText(tasksCount, faUnit: "کار", enUnit: "task", fa: fa))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                .padding(.top, 5)
            }
        }
    }

    private func countText(_ count: Int, faUnit: String, enUnit: String, fa: Bool) -> String {
        if fa { return "\(digits(count)) \(faUnit)" }
        return "\(count) \(count == 1 ? enUnit : "\(enUnit)s")"
    }
}

// MARK: - #2 Nowruz Countdown Ring (.systemSmall)
struct NowruzCountdownRingView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let info = WidgetDateHelper.yearProgress(for: today, primary: primary, fa: fa)
            let remaining = today.yearProgress(primary).remaining
            let yearNum = today.parts(primary).year ?? 1405

            VStack(spacing: 4) {
                HStack {
                    Text(WidgetDateHelper.dayMonthYearTitle(today, kind: primary))
                        .font(WidgetFont.bold(9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(info.percentText)
                        .font(WidgetFont.bold(10))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                        .widgetAccentable()
                        .fixedSize()
                }

                Spacer(minLength: 0)

                ZStack {
                    Circle()
                        .stroke(theme.divider, lineWidth: 7.5)
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.01, min(1.0, info.fraction))))
                        .stroke(theme.accentBar, style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .widgetAccentable()

                    VStack(spacing: 1) {
                        Text(WidgetDateHelper.num(remaining, fa: fa))
                            .font(WidgetFont.bold(25))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(primary == .persian
                             ? (fa ? "روز تا نوروز" : "to Nowruz")
                             : (fa ? "روز تا سال نو" : "to Jan 1"))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                }
                .frame(width: 96, height: 96)

                Spacer(minLength: 0)

                Text(fa
                     ? "روز \(digits(info.elapsed)) از \(digits(info.total)) · \(digits(yearNum))"
                     : "Day \(info.elapsed)/\(info.total) · \(yearNum)")
                    .font(WidgetFont.regular(9))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

// MARK: - #3 Dual-Date Flip + Weather (.systemSmall)
struct DualDateFlipWeatherView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .convert(entry.today), padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa

            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    if let weather = entry.snapshot.weather {
                        WidgetWeatherPill(weather: weather, fa: fa, theme: theme, compact: true)
                    } else {
                        Text(fa ? "تبدیل تاریخ" : "Dual Date")
                            .font(WidgetFont.bold(9.5))
                            .foregroundStyle(theme.accent)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Text(WidgetDateHelper.utcOffset(entry.snapshot.timeZone, at: entry.date))
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .environment(\.layoutDirection, .leftToRight)
                }

                WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(fa ? "خورشیدی" : "PERSIAN")
                                .font(WidgetFont.bold(8.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(WidgetDateHelper.weekdayName(today, fa: true))
                                .font(WidgetFont.regular(9))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Text(WidgetDateHelper.dayMonthYearTitle(today, kind: .persian))
                            .font(WidgetFont.bold(13.5))
                            .monospacedDigit()
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxHeight: .infinity)

                WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(fa ? "میلادی" : "GREGORIAN")
                                .font(WidgetFont.bold(8.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(WidgetDateHelper.weekdayName(today, fa: false))
                                .font(WidgetFont.regular(9))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        Text(WidgetDateHelper.dayMonthYearTitle(today, kind: .gregorian))
                            .font(WidgetFont.bold(13))
                            .monospacedDigit()
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

// MARK: - #11 Tear-Off Desk Calendar Poster (.systemSmall)
struct TearOffCalendarPosterView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 0) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let occasion = WidgetDateHelper.firstOccasionText(today, snapshot: entry.snapshot)
            let weather = entry.snapshot.style.showWeather ? entry.snapshot.weather : nil
            let hasEv = entry.snapshot.style.showDots && entry.snapshot.hasEvent(on: today)
            let hasTk = entry.snapshot.style.showDots && entry.snapshot.hasUncheckedTask(on: today)

            VStack(spacing: 0) {
                HStack {
                    Text(WidgetDateHelper.monthYearTitle(today, kind: primary))
                        .font(WidgetFont.bold(10.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(WidgetDateHelper.weekdayName(today, fa: fa, short: !fa))
                        .font(WidgetFont.regular(10))
                        .opacity(0.92)
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(theme.isMonochrome ? AnyShapeStyle(.primary.opacity(0.22)) : AnyShapeStyle(theme.accentBar))

                VStack(spacing: 0) {
                    Spacer(minLength: 4)

                    Text(WidgetDateHelper.dayString(today, kind: primary, fa: fa))
                        .font(WidgetFont.bold(weather == nil ? 48 : 44))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.top, weather == nil ? -13 : -12)
                        .padding(.bottom, weather == nil ? -20.5 : -19)

                    if let occasion {
                        Text(occasion)
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 14)
                            .padding(.top, 3)
                    }

                    Spacer(minLength: 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let weather {
                    Divider().overlay(theme.divider.opacity(0.75))
                    HStack(spacing: 4) {
                        Image(systemName: weather.symbolName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.isMonochrome ? Color.primary : Color.orange)
                        Text(weather.shortTemperature(persian: fa))
                            .font(WidgetFont.bold(10))
                            .monospacedDigit()
                        Text(weather.cityName(persian: fa))
                            .font(WidgetFont.regular(9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4.5)
                    .background(theme.cardFill.opacity(0.55))
                }

                Divider().overlay(theme.divider)

                HStack {
                    Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                        .font(WidgetFont.regular(9.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        if hasEv { Circle().fill(theme.eventDot).frame(width: 5, height: 5) }
                        if hasTk { Circle().fill(theme.taskDot).frame(width: 5, height: 5) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 7)
                .padding(.bottom, 11)
            }
        }
    }
}

// MARK: - #12 Focused Task Checklist (.systemSmall)
struct FocusedTaskChecklistView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let tasks = entry.snapshot.tasks(on: today)
            let doneCount = tasks.filter(\.done).count
            let visible = Array(tasks.prefix(3))

            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text(fa
                         ? "کارهای \(WidgetDateHelper.dayMonthShort(today, kind: entry.primary))"
                         : "Tasks · \(WidgetDateHelper.dayMonthShort(today, kind: entry.primary))")
                        .font(WidgetFont.bold(10.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Text("\(WidgetDateHelper.num(doneCount, fa: fa))/\(WidgetDateHelper.num(tasks.count, fa: fa))")
                        .font(WidgetFont.bold(9))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(theme.pillFill))
                        .fixedSize()
                }

                Divider().overlay(theme.divider)

                if visible.isEmpty {
                    Spacer(minLength: 0)
                    Text(fa ? "کاری برای امروز نیست" : "No tasks today")
                        .font(WidgetFont.regular(10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                } else {
                    VStack(spacing: 6) {
                        ForEach(visible) { item in
                            WidgetAgendaRow(
                                item: item,
                                snapshot: entry.snapshot,
                                theme: theme,
                                fontSize: 10.5,
                                showMeta: false,
                                interactive: true
                            )
                        }
                    }
                    Spacer(minLength: 0)
                }

                Link(destination: WidgetDeepLink.newItem(.task, today).url) {
                    Text(fa ? "+ کار جدید" : "+ New Task")
                        .font(WidgetFont.bold(9.5))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.pillFill))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - #13 Weather & Dual-Time Tile (.systemSmall)
struct WeatherDualTimeTileView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let localZone = entry.snapshot.timeZone
            let chosenCity = entry.dualTimeCity
            let chosenZone = chosenCity.timeZone

            VStack(spacing: 6) {
                HStack(alignment: .top, spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.snapshot.weather?.shortTemperature(persian: fa) ?? (fa ? "—" : "—"))
                            .font(WidgetFont.bold(23))
                            .monospacedDigit()
                            .lineLimit(1)
                        Text(entry.snapshot.weather.map { "\($0.cityName(persian: fa)) · \($0.conditionTitle(persian: fa))" }
                             ?? (fa ? "هواشناسی غیرفعال" : "Weather off"))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                    Image(systemName: entry.snapshot.weather?.symbolName ?? "clock.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(theme.isMonochrome ? Color.primary : Color.orange)
                        .fixedSize()
                }

                WidgetCard(theme: theme, cornerRadius: 10, paddingH: 8, paddingV: 6) {
                    VStack(spacing: 5) {
                        HStack {
                            Text(fa ? "محلی" : "Local")
                                .font(WidgetFont.regular(10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 4)
                            Text(WidgetDateHelper.clockString(entry.date, zone: localZone, fa: fa))
                                .font(WidgetFont.bold(11))
                                .monospacedDigit()
                                .fixedSize()
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        Divider().overlay(theme.divider)
                        HStack {
                            Text(chosenCity.name(fa: fa))
                                .font(WidgetFont.regular(10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 4)
                            Text(WidgetDateHelper.clockString(entry.date, zone: chosenZone, fa: fa))
                                .font(WidgetFont.bold(11))
                                .monospacedDigit()
                                .fixedSize()
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }

                HStack {
                    Text(WidgetDateHelper.dayMonthYearTitle(today, kind: .persian))
                        .font(WidgetFont.regular(9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(WidgetDateHelper.dayMonthShort(today, kind: .gregorian))
                        .font(WidgetFont.regular(9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
        }
    }
}
