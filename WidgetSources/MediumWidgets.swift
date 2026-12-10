import AppIntents
import SwiftUI
import WidgetKit

// MARK: - #4 Today + Live Agenda Split (.systemMedium)
struct TodayAgendaSplitView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let todayItems = entry.snapshot.items(on: today)
            let visible = Array(todayItems.prefix(4))
            let overdueCount = entry.snapshot.overdue.count
            let occasion = WidgetDateHelper.firstOccasionText(today, snapshot: entry.snapshot)

            HStack(spacing: 11) {
                // Date Column (~40%)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(WidgetDateHelper.weekdayName(today, fa: fa, short: !fa))
                            .font(WidgetFont.bold(10))
                            .foregroundStyle(theme.accent)
                            .widgetAccentable()
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 2)
                        WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: true)
                    }

                    Spacer(minLength: 4)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(WidgetDateHelper.dayString(today, kind: primary, fa: fa))
                            .font(WidgetFont.bold(32))
                            .monospacedDigit()
                            .lineLimit(1)
                        Text(primary == .persian
                             ? persianMonths[max(0, min(11, (today.parts(.persian).month ?? 1) - 1))]
                             : westernMonths[max(0, min(11, (today.parts(.gregorian).month ?? 1) - 1))])
                            .font(WidgetFont.bold(13))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                        .font(WidgetFont.regular(9.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)

                    Spacer(minLength: 4)

                    if let occasion {
                        Text("✦ \(occasion)")
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else {
                        Text(WidgetDateHelper.yearProgress(for: today, primary: primary, fa: fa).remainingText)
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(width: 132, alignment: .leading)

                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 0.75)

                // Agenda Column (~60%)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text(fa ? "برنامه امروز" : "Today’s Agenda")
                            .font(WidgetFont.bold(11))
                            .lineLimit(1)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        if overdueCount > 0 {
                            Text(fa ? "\(digits(overdueCount)) معوقه" : "\(overdueCount) overdue")
                                .font(WidgetFont.bold(9))
                                .foregroundStyle(theme.overdueTint)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(theme.overdueTint.opacity(0.16)))
                                .fixedSize()
                        }
                    }

                    if visible.isEmpty {
                        Spacer(minLength: 0)
                        Text(fa ? "امروز برنامه یا کاری ثبت نشده" : "Clear schedule today")
                            .font(WidgetFont.regular(10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                    } else {
                        VStack(spacing: 5.5) {
                            ForEach(visible) { item in
                                WidgetAgendaRow(
                                    item: item,
                                    snapshot: entry.snapshot,
                                    theme: theme,
                                    fontSize: 10.5,
                                    metaSize: 9,
                                    interactive: true
                                )
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    if todayItems.count > visible.count {
                        Text(fa
                             ? "+\(digits(todayItems.count - visible.count)) مورد دیگر"
                             : "+\(todayItems.count - visible.count) more")
                            .font(WidgetFont.bold(9))
                            .foregroundStyle(theme.accent)
                            .lineLimit(1)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - #5 Compact Month Mini-Grid (.systemMedium)
// User refinement: NO yellow circle around today; day added to right-side (RTL) month+year header.
struct CompactMonthMiniGridView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let offset = entry.uiState.monthOffset(for: WidgetKindID.compactMonthGrid)
            let shownMonth = offset == 0 ? today : today.moveMonth(offset, primary)
            let titleText = offset == 0
                ? WidgetDateHelper.dayMonthYearTitle(today, kind: primary)
                : WidgetDateHelper.monthYearTitle(shownMonth, kind: primary)
            let progress = WidgetDateHelper.yearProgress(for: today, primary: primary, fa: fa)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(titleText)
                            .font(WidgetFont.bold(11.5))
                            .monospacedDigit()
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 3) {
                            Button(intent: StepWidgetMonthIntent(delta: -1, widgetKind: WidgetKindID.compactMonthGrid)) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(theme.pillFill))
                            }
                            .buttonStyle(.plain)

                            Button(intent: StepWidgetMonthIntent(delta: 1, widgetKind: WidgetKindID.compactMonthGrid)) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(theme.pillFill))
                            }
                            .buttonStyle(.plain)
                        }
                        .fixedSize()
                        .environment(\.layoutDirection, .leftToRight)
                    }

                    Button(intent: StepWidgetMonthIntent(delta: 0, widgetKind: WidgetKindID.compactMonthGrid)) {
                        Text(WidgetDateHelper.fullHeaderDate(
                            today,
                            kind: primary == .persian ? .gregorian : .persian,
                            fa: primary != .persian
                        ))
                            .font(WidgetFont.regular(9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                            .padding(.top, 2)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    Button(intent: StepWidgetMonthIntent(delta: 0, widgetKind: WidgetKindID.compactMonthGrid)) {
                        WidgetCard(theme: theme, cornerRadius: 9, paddingH: 8, paddingV: 6) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(fa
                                         ? "امروز \(WidgetDateHelper.dayMonthShort(today, kind: primary))"
                                         : "Today · \(WidgetDateHelper.dayMonthShort(today, kind: primary))")
                                        .font(WidgetFont.bold(9.5))
                                        .foregroundStyle(offset == 0 ? AnyShapeStyle(.primary) : AnyShapeStyle(theme.accent))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 2)
                                    Text(progress.percentText)
                                        .font(WidgetFont.regular(9))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .fixedSize()
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(theme.divider)
                                        Capsule().fill(theme.accentBar)
                                            .frame(width: max(3, geo.size.width * CGFloat(progress.fraction)))
                                            .widgetAccentable()
                                    }
                                }
                                .frame(height: 4)

                                Text(progress.remainingText)
                                    .font(WidgetFont.regular(8.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 8) {
                        HStack(spacing: 3) {
                            Circle().fill(theme.eventDot).frame(width: 5, height: 5)
                            Text(fa ? "رویداد" : "Event").font(WidgetFont.regular(8.5)).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 3) {
                            Circle().fill(theme.taskDot).frame(width: 5, height: 5)
                            Text(fa ? "کار" : "Task").font(WidgetFont.regular(8.5)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 5)
                }
                .frame(width: 138, alignment: .leading)

                WidgetCard(theme: theme, cornerRadius: 12, paddingH: 6, paddingV: 6) {
                    WidgetMonthGridView(
                        monthAnchor: shownMonth,
                        today: today,
                        snapshot: entry.snapshot,
                        theme: theme,
                        compact: true,
                        showTodayCircle: false
                    )
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - #6 Up Next & Nowruz Strip (.systemMedium)
struct UpNextNowruzStripView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let todayEvents = entry.snapshot.events(on: today)
            let nextTimed = todayEvents.first { ($0.start ?? .distantPast) >= entry.date } ?? todayEvents.first
            let topTask = entry.snapshot.tasks(on: today).first { !$0.done } ?? entry.snapshot.tasks(on: today).first

            VStack(spacing: 7) {
                WidgetCountdownBar(day: today, primary: entry.primary, fa: fa, theme: theme)

                WidgetCard(theme: theme, cornerRadius: 12, paddingH: 10, paddingV: 8) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(theme.isMonochrome ? Color.primary : (nextTimed?.accentColor ?? theme.eventDot))
                            .frame(width: 3.5, height: 34)
                            .fixedSize()

                        VStack(alignment: .leading, spacing: 2) {
                            if let ev = nextTimed {
                                Text(upNextBadge(for: ev))
                                    .font(WidgetFont.bold(9))
                                    .foregroundStyle(theme.accent)
                                    .widgetAccentable()
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text(ev.title)
                                    .font(WidgetFont.bold(12))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text(eventSubtitle(for: ev))
                                    .font(WidgetFont.regular(9.5))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            } else {
                                Text(fa ? "برنامه بعدی" : "UP NEXT")
                                    .font(WidgetFont.bold(9))
                                    .foregroundStyle(theme.accent)
                                    .lineLimit(1)
                                Text(fa ? "رویداد دیگری برای امروز نیست" : "No more events today")
                                    .font(WidgetFont.bold(11.5))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Text(WidgetDateHelper.fullHeaderDate(today, kind: entry.primary, fa: fa))
                                    .font(WidgetFont.regular(9.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        Link(destination: WidgetDeepLink.newItem(.event, today).url) {
                            Text(fa ? "+ جدید" : "+ New")
                                .font(WidgetFont.bold(10))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.pillFill))
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                    }
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 8) {
                    if let task = topTask {
                        WidgetAgendaRow(
                            item: task,
                            snapshot: entry.snapshot,
                            theme: theme,
                            fontSize: 10.5,
                            showMeta: false,
                            interactive: true
                        )
                    } else {
                        Text(fa ? "همه کارهای امروز انجام شد ✓" : "All tasks completed ✓")
                            .font(WidgetFont.regular(10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: true)
                }
            }
        }
    }

    private func upNextBadge(for event: WidgetAgendaItem) -> String {
        let fa = entry.fa
        guard let start = event.start else {
            return fa ? "رویداد تمام‌روز امروز" : "ALL-DAY EVENT TODAY"
        }
        let mins = Int(round(start.timeIntervalSince(entry.date) / 60))
        if mins <= 0 {
            return fa ? "در حال برگزاری" : "HAPPENING NOW"
        } else if mins < 60 {
            return fa ? "برنامه بعدی · تا \(digits(mins)) دقیقه دیگر" : "UP NEXT · IN \(mins) MIN"
        } else {
            let h = mins / 60
            return fa ? "برنامه بعدی · تا \(digits(h)) ساعت دیگر" : "UP NEXT · IN \(h) HR"
        }
    }

    private func eventSubtitle(for event: WidgetAgendaItem) -> String {
        let fa = entry.fa
        let base = event.start.map { WidgetDateHelper.clockString($0, zone: entry.snapshot.timeZone, fa: fa) }
            ?? (fa ? "تمام‌روز" : "All day")
        let source = event.safeSourceLabel
        return source.isEmpty ? base : "\(base) · \(source)"
    }
}

// MARK: - #7 Holidays & Observances Horizon (.systemMedium)
struct HolidaysHorizonView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa
            let year = today.parts(.persian).year ?? 1405
            let upcoming = WidgetDateHelper.upcomingHolidays(from: today, snapshot: entry.snapshot, limit: 3)

            VStack(spacing: 5) {
                HStack {
                    Text(fa ? "مناسبت‌ها و تعطیلات پیش‌رو" : "Upcoming Holidays & Observances")
                        .font(WidgetFont.bold(10.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Text(fa ? "تقویم رسمی \(digits(year))" : "Official \(year)")
                        .font(WidgetFont.regular(9))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }

                VStack(spacing: 4) {
                    ForEach(upcoming) { item in
                        WidgetCard(theme: theme, cornerRadius: 9, paddingH: 8, paddingV: 3.5) {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(item.isHoliday ? theme.holiday : theme.accentBar)
                                    .frame(width: 3, height: 20)
                                    .fixedSize()

                                VStack(alignment: .leading, spacing: -1) {
                                    Text(item.title)
                                        .font(WidgetFont.bold(10))
                                        .foregroundStyle(item.isHoliday ? theme.holiday : .primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                    Text("\(WidgetDateHelper.dayMonthShort(item.day, kind: entry.primary)) · \(item.badge)")
                                        .font(WidgetFont.regular(8.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                                Text(fa ? "\(digits(item.daysAway)) روز" : "\(item.daysAway)d")
                                    .font(WidgetFont.bold(8.5))
                                    .monospacedDigit()
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(theme.pillFill))
                                    .fixedSize()
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - #14 7-Day Week Strip + Agenda (.systemMedium)
struct WeekStripAgendaView: View {
    let entry: DalWidgetEntry

    private var weekDays: [CivilDay] {
        let today = entry.today
        let primary = entry.primary
        let wd = today.parts(primary).weekday ?? 1 // 1=Sun..7=Sat
        let lead = primary == .persian ? (wd % 7) : (wd - 1)
        let start = today.adding(-lead)
        let list = (0..<7).map { start.adding($0) }
        return primary == .persian ? list.reversed() : list
    }

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let secondary: Calendar.Identifier = primary == .persian ? .gregorian : .persian
            let weekHeaders = primary == .persian
                ? ["ج", "پ", "چ", "س", "د", "ی", "ش"]
                : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let todayItems = entry.snapshot.items(on: today)
            let visible = Array(todayItems.prefix(2))

            VStack(spacing: 7) {
                HStack(spacing: 4) {
                    ForEach(Array(weekDays.enumerated()), id: \.offset) { idx, day in
                        let isToday = day == today
                        let isHol = WidgetDateHelper.isDayHoliday(day, snapshot: entry.snapshot)
                        let hasEv = entry.snapshot.style.showDots && entry.snapshot.hasEvent(on: day)
                        let hasTk = entry.snapshot.style.showDots && entry.snapshot.hasUncheckedTask(on: day)
                        let pDay = day.parts(primary).day ?? 1
                        let sDay = day.parts(secondary).day ?? 1

                        VStack(spacing: 2) {
                            Text(weekHeaders[idx])
                                .font(WidgetFont.bold(8.5))
                                .foregroundStyle(isHol ? theme.holiday : (isToday ? theme.accent : .secondary))
                                .lineLimit(1)
                            Text(primary == .persian ? digits(pDay) : String(pDay))
                                .font(isToday ? WidgetFont.bold(12.5) : WidgetFont.regular(12))
                                .monospacedDigit()
                                .foregroundStyle(isHol ? theme.holiday : .primary)
                                .lineLimit(1)
                            Text(secondary == .persian ? digits(sDay) : String(sDay))
                                .font(WidgetFont.regular(8))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            HStack(spacing: 2) {
                                if hasEv { Circle().fill(theme.eventDot).frame(width: 3, height: 3) }
                                if hasTk { Circle().fill(theme.taskDot).frame(width: 3, height: 3) }
                            }
                            .frame(height: 3.5)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isToday ? theme.cardFill : .clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isToday ? theme.accent : .clear, lineWidth: 1.2)
                        )
                    }
                }
                .environment(\.layoutDirection, .leftToRight)

                WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 7) {
                    if visible.isEmpty {
                        Text(fa ? "امروز برنامه یا کاری ثبت نشده" : "No events or tasks today")
                            .font(WidgetFont.regular(10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(spacing: 5) {
                            ForEach(Array(visible.enumerated()), id: \.element.id) { idx, item in
                                let overflow = (idx == visible.count - 1 && todayItems.count > visible.count)
                                    ? (fa ? "+\(digits(todayItems.count - visible.count)) مورد دیگر" : "+\(todayItems.count - visible.count) more")
                                    : nil
                                WidgetAgendaRow(
                                    item: item,
                                    snapshot: entry.snapshot,
                                    theme: theme,
                                    fontSize: 10.5,
                                    metaSize: 9,
                                    customMeta: overflow,
                                    interactive: true
                                )
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

// MARK: - #15 World Clocks & Dual Calendar Bar (.systemMedium)
struct WorldClocksDualBarView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 11) { theme in
            let today = entry.today
            let fa = entry.fa
            let raw = entry.worldClockCities
            let defaults = WidgetSavedCity.defaultWorldClocks
            let cities: [WidgetSavedCity] = (0..<3).map { idx in
                idx < raw.count ? raw[idx] : defaults[idx]
            }
            let rem = today.yearProgress(entry.primary).remaining
            let first = cities[0]
            let last = cities[2]
            let diffMinutes = (first.timeZone.secondsFromGMT(for: entry.date) - last.timeZone.secondsFromGMT(for: entry.date)) / 60
            let diffSign = diffMinutes >= 0 ? "+" : "−"
            let diffH = abs(diffMinutes) / 60
            let diffM = abs(diffMinutes) % 60
            let mmFa = diffM < 10 ? "۰\(digits(diffM))" : digits(diffM)
            let diffText = fa
                ? "اختلاف \(first.name(fa: true))–\(last.name(fa: true)): \(diffSign)\(digits(diffH)):\(mmFa)"
                : (diffM == 0
                    ? "\(first.name(fa: false))–\(last.name(fa: false)): \(diffSign)\(diffH)h"
                    : "\(first.name(fa: false))–\(last.name(fa: false)): \(diffSign)\(diffH)h \(diffM)m")

            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    Text(WidgetDateHelper.fullHeaderDate(today, kind: entry.primary, fa: fa))
                        .font(WidgetFont.bold(11))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Text("\(WidgetDateHelper.secondaryDate(today, primary: entry.primary)) · \(WidgetDateHelper.num(rem, fa: fa))\(fa ? " روز" : "d")")
                        .font(WidgetFont.regular(9.5))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }

                HStack(spacing: 7) {
                    ForEach(Array(cities.enumerated()), id: \.offset) { _, city in
                        let zone = city.timeZone
                        let hour = CivilDay.calendar(.gregorian, zone).component(.hour, from: entry.date)
                        let isDay = (6..<19).contains(hour)
                        WidgetCard(theme: theme, cornerRadius: 11, paddingH: 9, paddingV: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(city.name(fa: fa))
                                        .font(WidgetFont.bold(10.5))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 2)
                                    Image(systemName: isDay ? "sun.max.fill" : "moon.stars.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(theme.isMonochrome ? Color.primary : (isDay ? Color.orange : Color.indigo))
                                }
                                Text(WidgetDateHelper.clockString(entry.date, zone: zone, fa: fa))
                                    .font(WidgetFont.bold(17))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .environment(\.layoutDirection, .leftToRight)
                                Text(WidgetDateHelper.utcOffset(zone, at: entry.date))
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                HStack {
                    Text(diffText)
                        .font(WidgetFont.regular(9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(fa ? "\(digits(WidgetWorldCityCatalog.all.count)) شهر" : "\(WidgetWorldCityCatalog.all.count) Cities")
                        .font(WidgetFont.bold(9))
                        .foregroundStyle(theme.accent)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 3)
        }
    }
}

// MARK: - #16 Persian Seasons & Solar Milestones (.systemMedium)
struct PersianSeasonsMilestonesView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let showSecondary = entry.snapshot.secondary && entry.snapshot.style.showSecondaryDates
            let season = WidgetDateHelper.season(for: today, primary: primary, fa: fa)
            let milestones = WidgetDateHelper.nextMilestones(
                from: today,
                primary: primary,
                regions: entry.snapshot.regionSet,
                showSecondary: showSecondary,
                fa: fa
            )
            let headerText = fa
                ? "\(season.currentName) \(digits(season.yearNumber)) · روز \(digits(season.dayInSeason)) از \(digits(season.seasonLength))"
                : "\(season.currentName) \(season.yearNumber) · Day \(season.dayInSeason)/\(season.seasonLength)"
            let yearPercentText = fa ? "\(digits(season.yearPercent))٪ سال" : "\(season.yearPercent)% Year"

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: season.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.accent)
                        .widgetAccentable()
                    Text(verbatim: headerText)
                        .font(WidgetFont.bold(11.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: yearPercentText)
                        .font(WidgetFont.bold(10))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                        .widgetAccentable()
                        .fixedSize()
                }

                HStack(spacing: 6) {
                    ForEach(Array(season.segments.enumerated()), id: \.offset) { _, seg in
                        VStack(spacing: 4) {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(theme.divider)
                                    Capsule()
                                        .fill(theme.accentBar.opacity(seg.active ? 1.0 : 0.65))
                                        .frame(width: seg.fraction > 0 ? max(4, geo.size.width * CGFloat(seg.fraction)) : 0)
                                        .widgetAccentable()
                                }
                            }
                            .frame(height: 6)

                            Text(seg.name)
                                .font(seg.active ? WidgetFont.bold(9.5) : WidgetFont.regular(9))
                                .foregroundStyle(seg.active ? .primary : .secondary)
                                .lineLimit(1)
                        }
                    }
                }

                HStack(spacing: 7) {
                    ForEach(milestones) { m in
                        WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 7) {
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(m.title)
                                        .font(WidgetFont.bold(10.5))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Text(m.dateLabel)
                                        .font(WidgetFont.regular(8.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                                Text(fa ? "\(digits(m.daysAway)) روز" : "\(m.daysAway)d")
                                    .font(WidgetFont.bold(9.5))
                                    .monospacedDigit()
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(theme.pillFill))
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - #17 Quick Actions & Overdue Radar (.systemMedium)
struct QuickActionsOverdueRadarView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 15) { theme in
            let today = entry.today
            let fa = entry.fa
            let overdue = entry.snapshot.overdue
            let topOverdue = Array(overdue.prefix(3))

            HStack(spacing: 10) {
                // 2x2 Quick Action Pad
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        actionTile(title: fa ? "رویداد" : "Event", symbol: "plus.circle.fill", tint: theme.eventDot, url: WidgetDeepLink.newItem(.event, today).url, theme: theme)
                        actionTile(title: fa ? "کار جدید" : "Task", symbol: "checkmark.circle.fill", tint: theme.taskDot, url: WidgetDeepLink.newItem(.task, today).url, theme: theme)
                    }
                    HStack(spacing: 6) {
                        actionTile(title: fa ? "تبدیل" : "Convert", symbol: "arrow.left.arrow.right", tint: theme.accent, url: WidgetDeepLink.convert(today).url, theme: theme)
                        actionTile(title: fa ? "تقویم" : "Calendar", symbol: "calendar", tint: theme.accent, url: WidgetDeepLink.today.url, theme: theme)
                    }
                }
                .frame(width: 130)

                // Overdue Radar
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Text(fa ? "کارهای معوقه" : "Overdue")
                            .font(WidgetFont.bold(10.5))
                            .lineLimit(1)
                            .fixedSize()
                        Text(WidgetDateHelper.dayMonthShort(today, kind: entry.primary))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        Text(fa ? "\(digits(overdue.count)) باقی‌مانده" : "\(overdue.count) open")
                            .font(WidgetFont.bold(8.5))
                            .monospacedDigit()
                            .foregroundStyle(overdue.isEmpty ? .secondary : theme.overdueTint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(overdue.isEmpty ? theme.pillFill : theme.overdueTint.opacity(0.16)))
                            .fixedSize()
                    }

                    WidgetCard(theme: theme, cornerRadius: 11, paddingH: 8, paddingV: 7) {
                        if topOverdue.isEmpty {
                            Text(fa ? "هیچ کار معوقه‌ای ندارید ✓" : "Zero overdue tasks ✓")
                                .font(WidgetFont.regular(10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        } else {
                            VStack(spacing: 7) {
                                ForEach(topOverdue) { item in
                                    let daysAgo = max(1, Int(round(today.noon.timeIntervalSince(item.day.noon) / 86400)))
                                    WidgetAgendaRow(
                                        item: item,
                                        snapshot: entry.snapshot,
                                        theme: theme,
                                        fontSize: 10.5,
                                        metaSize: 9,
                                        customMeta: fa ? "\(digits(daysAgo)) روز" : "\(daysAgo)d",
                                        interactive: true
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func actionTile(title: String, symbol: String, tint: Color, url: URL, theme: WidgetTheme) -> some View {
        Link(destination: url) {
            WidgetCard(theme: theme, cornerRadius: 11, paddingH: 6, paddingV: 6) {
                VStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.isMonochrome ? Color.primary : tint)
                    Text(title)
                        .font(WidgetFont.bold(9.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .buttonStyle(.plain)
    }
}
