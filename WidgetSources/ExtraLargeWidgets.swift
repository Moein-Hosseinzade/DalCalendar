import AppIntents
import SwiftUI
import WidgetKit

// MARK: - #10 Panoramic Desktop Studio Board (.systemExtraLarge)
// User refinements: Accent-tinted circle around today; day added to top-right (RTL) month+year header;
// independent per-widget month navigation; expanded month grid fills vertical space between top header and countdown bar.
struct PanoramicDesktopBoardView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 14) { theme in
            let today = entry.today
            let tomorrow = today.adding(1)
            let fa = entry.fa
            let primary = entry.primary
            let offset = entry.uiState.monthOffset(for: WidgetKindID.panoramicBoard)
            let shownMonth = offset == 0 ? today : today.moveMonth(offset, primary)
            let headerMonthTitle = offset == 0
                ? WidgetDateHelper.dayMonthYearTitle(today, kind: primary)
                : WidgetDateHelper.monthYearTitle(shownMonth, kind: primary)

            let todayItems = entry.snapshot.items(on: today)
            let visibleToday = Array(todayItems.prefix(4))
            let overdueCount = entry.snapshot.overdue.count
            let occasion = WidgetDateHelper.firstOccasionText(today, snapshot: entry.snapshot)
            let tomorrowFirst = entry.snapshot.items(on: tomorrow).first
            let nextHoliday = WidgetDateHelper.upcomingHolidays(from: today, snapshot: entry.snapshot, limit: 1).first

            HStack(spacing: 14) {
                // Pane 1 (Right in RTL): Month Grid + Countdown Bar
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(headerMonthTitle)
                                .font(WidgetFont.bold(15))
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(subtitle(shownMonth, primary: primary))
                                .font(WidgetFont.regular(10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 4) {
                            Button(intent: StepWidgetMonthIntent(delta: -1, widgetKind: WidgetKindID.panoramicBoard)) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 9, weight: .bold))
                                    .frame(width: 21, height: 21)
                                    .background(Circle().fill(theme.pillFill))
                            }
                            .buttonStyle(.plain)

                            Button(intent: StepWidgetMonthIntent(delta: 0, widgetKind: WidgetKindID.panoramicBoard)) {
                                Text(fa ? "امروز" : "Today")
                                    .font(WidgetFont.bold(9.5))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(theme.pillFill))
                            }
                            .buttonStyle(.plain)

                            Button(intent: StepWidgetMonthIntent(delta: 1, widgetKind: WidgetKindID.panoramicBoard)) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .frame(width: 21, height: 21)
                                    .background(Circle().fill(theme.pillFill))
                            }
                            .buttonStyle(.plain)
                        }
                        .fixedSize()
                        .environment(\.layoutDirection, .leftToRight)
                    }

                    WidgetCard(theme: theme, cornerRadius: 14, paddingH: 9, paddingV: 7) {
                        WidgetMonthGridView(
                            monthAnchor: shownMonth,
                            today: today,
                            snapshot: entry.snapshot,
                            theme: theme,
                            compact: false,
                            expanded: true,
                            showTodayCircle: true
                        )
                        .frame(maxHeight: .infinity)
                    }
                    .padding(.vertical, 8)
                    .frame(maxHeight: .infinity)

                    WidgetCountdownBar(day: today, primary: primary, fa: fa, theme: theme)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 0.75)

                // Pane 2 (Left in RTL): Today Hero + Weather + Agenda + Tomorrow + Next Holiday
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: fa))
                                .font(WidgetFont.bold(14.5))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if let occasion {
                                Text("✦ \(occasion)")
                                    .font(WidgetFont.regular(10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            } else {
                                Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                                    .font(WidgetFont.regular(10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                            }
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        if entry.snapshot.style.showWeather {
                            WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: false)
                                .fixedSize()
                        }
                    }

                    Divider().overlay(theme.divider)

                    HStack(spacing: 6) {
                        Text(fa ? "برنامه امروز" : "Today’s Schedule")
                            .font(WidgetFont.bold(11))
                            .lineLimit(1)
                        Spacer(minLength: 4)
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

                    WidgetCard(theme: theme, cornerRadius: 12, paddingH: 10, paddingV: 9) {
                        if visibleToday.isEmpty {
                            Text(fa ? "امروز برنامه یا کاری ثبت نشده" : "No events or tasks today")
                                .font(WidgetFont.regular(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        } else {
                            VStack(spacing: 7) {
                                ForEach(visibleToday) { item in
                                    WidgetAgendaRow(
                                        item: item,
                                        snapshot: entry.snapshot,
                                        theme: theme,
                                        fontSize: 11,
                                        metaSize: 9.5,
                                        interactive: true
                                    )
                                }
                                if todayItems.count > visibleToday.count {
                                    Text(fa
                                         ? "+\(digits(todayItems.count - visibleToday.count)) مورد دیگر"
                                         : "+\(todayItems.count - visibleToday.count) more")
                                        .font(WidgetFont.bold(9.5))
                                        .foregroundStyle(theme.accent)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .frame(maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .frame(maxHeight: .infinity)

                    HStack(spacing: 8) {
                        WidgetCard(theme: theme, cornerRadius: 11, paddingH: 9, paddingV: 7) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(fa
                                     ? "فردا · \(WidgetDateHelper.dayMonthShort(tomorrow, kind: primary))"
                                     : "Tomorrow · \(WidgetDateHelper.dayMonthShort(tomorrow, kind: primary))")
                                    .font(WidgetFont.bold(9.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if let tom = tomorrowFirst {
                                    WidgetAgendaRow(
                                        item: tom,
                                        snapshot: entry.snapshot,
                                        theme: theme,
                                        fontSize: 10,
                                        showMeta: false,
                                        interactive: false
                                    )
                                } else {
                                    Text(fa ? "بدون برنامه" : "Nothing planned")
                                        .font(WidgetFont.regular(10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        WidgetCard(theme: theme, cornerRadius: 11, paddingH: 9, paddingV: 7) {
                            VStack(alignment: .leading, spacing: 3) {
                                if let hol = nextHoliday {
                                    Text(fa
                                         ? "مناسبت بعدی · \(digits(hol.daysAway)) روز"
                                         : "Next Holiday · \(hol.daysAway)d")
                                        .font(WidgetFont.bold(9.5))
                                        .foregroundStyle(hol.isHoliday ? theme.holiday : theme.accent)
                                        .lineLimit(1)
                                    Text("\(WidgetDateHelper.dayMonthShort(hol.day, kind: primary)) · \(hol.title)")
                                        .font(WidgetFont.regular(10))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                } else {
                                    Text(fa ? "تعطیل بعدی" : "Next Holiday")
                                        .font(WidgetFont.bold(9.5))
                                        .foregroundStyle(.secondary)
                                    Text("—").font(WidgetFont.regular(10)).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.bottom, 5)
        }
    }
}

// MARK: - #20 Year-at-a-Glance & Paginated 6-Item Agenda Board (.systemExtraLarge)
// User refinement: 6 items per page in Today's Events/Tasks, strictly truncated so long titles never collide.
struct YearGlancePaginatedBoardView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 14) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let progress = WidgetDateHelper.yearProgress(for: today, primary: .persian, fa: fa)
            let months = WidgetDateHelper.persianMonthProgress(for: today)
            let persianYear = today.parts(.persian).year ?? 1405

            let todayItems = entry.snapshot.items(on: today)
            let eventsCount = todayItems.filter { $0.kind == .event }.count
            let tasksCount = todayItems.filter { $0.kind == .task }.count
            let pageSize = 6
            let totalPages = max(1, (todayItems.count + pageSize - 1) / pageSize)
            let safePage = min(max(0, entry.uiState.agendaPage(for: WidgetKindID.yearGlanceBoard)), totalPages - 1)
            let startIdx = safePage * pageSize
            let endIdx = min(todayItems.count, startIdx + pageSize)
            let pageItems = startIdx < endIdx ? Array(todayItems[startIdx..<endIdx]) : []
            let upcoming = WidgetDateHelper.upcomingHolidays(from: today, snapshot: entry.snapshot, limit: 2)

            HStack(spacing: 14) {
                // Pane 1 (Right in RTL): 12-Month Solar Year Overview
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fa
                                 ? "سال \(digits(persianYear)) · \(WidgetDateHelper.dayMonthShort(today, kind: .persian))"
                                 : "Year \(persianYear) · \(WidgetDateHelper.dayMonthShort(today, kind: .gregorian))")
                                .font(WidgetFont.bold(15))
                                .monospacedDigit()
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(fa
                                 ? "نمای کلی ۱۲ ماه خورشیدی (روز \(digits(progress.elapsed)) از \(digits(progress.total)))"
                                 : "12-Month Solar Progress (Day \(progress.elapsed) / \(progress.total))")
                                .font(WidgetFont.regular(9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        Text(progress.percentText)
                            .font(WidgetFont.bold(10))
                            .monospacedDigit()
                            .foregroundStyle(theme.accent)
                            .widgetAccentable()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(theme.pillFill))
                            .fixedSize()
                    }

                    // 4x3 Grid of 12 Persian Months
                    VStack(spacing: 7) {
                        ForEach(0..<4, id: \.self) { row in
                            HStack(spacing: 7) {
                                ForEach(0..<3, id: \.self) { col in
                                    let m = months[row * 3 + col]
                                    let parts = m.name.split(separator: "|")
                                    let label = fa ? String(parts.first ?? "") : String(parts.last ?? "")

                                    WidgetCard(
                                        theme: theme,
                                        cornerRadius: 10,
                                        paddingH: 8,
                                        paddingV: 7,
                                        accentBorder: m.isCurrent ? theme.accent : nil
                                    ) {
                                        VStack(spacing: 6) {
                                            HStack(spacing: 2) {
                                                Text(label)
                                                    .font(m.isCurrent ? WidgetFont.bold(10.5) : WidgetFont.regular(10))
                                                    .foregroundStyle(m.isCurrent || m.fraction >= 1 ? .primary : .secondary)
                                                    .lineLimit(1)
                                                    .truncationMode(.tail)
                                                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                                Text(WidgetDateHelper.num(m.index, fa: fa))
                                                    .font(WidgetFont.regular(8.5))
                                                    .monospacedDigit()
                                                    .foregroundStyle(.secondary)
                                                    .fixedSize()
                                            }
                                            GeometryReader { geo in
                                                ZStack(alignment: .leading) {
                                                    Capsule().fill(theme.divider)
                                                    Capsule()
                                                        .fill(theme.accentBar.opacity(m.isCurrent ? 1.0 : 0.72))
                                                        .frame(width: m.fraction > 0 ? max(4, geo.size.width * CGFloat(m.fraction)) : 0)
                                                        .widgetAccentable()
                                                }
                                            }
                                            .frame(height: 4.5)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 10)
                    .frame(maxHeight: .infinity)

                    WidgetCountdownBar(day: today, primary: .persian, fa: fa, theme: theme)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 0.75)

                // Pane 2 (Left in RTL): 6-Item Truncated Paginated Agenda + Milestones
                VStack(spacing: 7) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: fa))
                                .font(WidgetFont.bold(14))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                                .font(WidgetFont.regular(9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        if entry.snapshot.style.showWeather {
                            WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: false)
                        }
                    }

                    Divider().overlay(theme.divider)

                    HStack(spacing: 6) {
                        Text(fa ? "برنامه و کارهای امروز" : "Today’s Events & Tasks")
                            .font(WidgetFont.bold(11))
                            .fixedSize()

                        Text(fa
                             ? "\(digits(eventsCount)) رویداد · \(digits(tasksCount)) کار"
                             : "\(eventsCount) ev · \(tasksCount) tasks")
                            .font(WidgetFont.regular(9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                        if totalPages > 1 {
                            HStack(spacing: 5) {
                                Button(intent: StepWidgetAgendaPageIntent(delta: -1, pageCount: totalPages, widgetKind: WidgetKindID.yearGlanceBoard)) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .frame(width: 19, height: 19)
                                        .background(Circle().fill(theme.pillFill))
                                }
                                .buttonStyle(.plain)

                                Text("\(WidgetDateHelper.num(safePage + 1, fa: fa))/\(WidgetDateHelper.num(totalPages, fa: fa))")
                                    .font(WidgetFont.bold(9.5))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .fixedSize()

                                Button(intent: StepWidgetAgendaPageIntent(delta: 1, pageCount: totalPages, widgetKind: WidgetKindID.yearGlanceBoard)) {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .frame(width: 19, height: 19)
                                        .background(Circle().fill(theme.pillFill))
                                }
                                .buttonStyle(.plain)
                            }
                            .fixedSize()
                            .environment(\.layoutDirection, .leftToRight)
                        }
                    }

                    // Top-Aligned 6-Item Strictly Truncated Agenda Card
                    WidgetCard(theme: theme, cornerRadius: 12, paddingH: 10, paddingV: 9) {
                        if pageItems.isEmpty {
                            Text(fa ? "امروز برنامه یا کاری ثبت نشده" : "No events or tasks scheduled today")
                                .font(WidgetFont.regular(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        } else {
                            VStack(spacing: 7) {
                                ForEach(pageItems) { item in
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
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .frame(maxHeight: .infinity)

                    // Bottom 2 Upcoming Holidays/Milestones
                    HStack(spacing: 7) {
                        ForEach(upcoming) { item in
                            WidgetCard(theme: theme, cornerRadius: 10, paddingH: 8, paddingV: 6) {
                                HStack(spacing: 6) {
                                    Text("\(WidgetDateHelper.dayMonthShort(item.day, kind: primary)) · \(item.title)")
                                        .font(WidgetFont.bold(9.5))
                                        .foregroundStyle(item.isHoliday ? theme.holiday : .primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                                    Text(fa ? "\(digits(item.daysAway)) روز" : "\(item.daysAway)d")
                                        .font(WidgetFont.bold(9))
                                        .monospacedDigit()
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(theme.pillFill))
                                        .fixedSize()
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
