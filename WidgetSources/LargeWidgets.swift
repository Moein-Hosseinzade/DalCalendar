import AppIntents
import SwiftUI
import WidgetKit

// MARK: - #8 Full Dual-Calendar Monthly Glass (.systemLarge — 344x344 pt)
// User refinements: NO yellow circle, NO IR text, NO bottom events/tasks/observances;
// +3pt top margin (15pt total) and generous bottom margin on the month grid card.
struct FullDualCalendarMonthlyView: View {
    let entry: DalWidgetEntry

    var body: some View {
        FullDualCalendarMonthlyBody(entry: entry, strikePassedDays: false, showAddEventButton: false)
    }
}

struct FullDualCalendarMonthlyCrossedView: View {
    let entry: DalWidgetEntry

    var body: some View {
        FullDualCalendarMonthlyBody(entry: entry, strikePassedDays: true, showAddEventButton: true)
    }
}

private struct FullDualCalendarMonthlyBody: View {
    let entry: DalWidgetEntry
    let strikePassedDays: Bool
    let showAddEventButton: Bool

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary

            VStack(spacing: 7) {
                ZStack {
                    HStack {
                        WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: true)
                        Spacer(minLength: 0)
                        if showAddEventButton {
                            Link(destination: WidgetDeepLink.newItem(.event, today).url) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(theme.accentBar)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(fa
                         ? "امروز: \(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: true))"
                         : "Today · \(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: false))")
                        .font(WidgetFont.bold(11.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 48)
                }
                .frame(minHeight: 22)

                WidgetCountdownBar(day: today, primary: primary, fa: fa, theme: theme)

                WidgetCard(theme: theme, cornerRadius: 15, paddingH: 10, paddingV: 8) {
                    VStack(spacing: 5) {
                        HStack(spacing: 6) {
                            Text(WidgetDateHelper.monthYearTitle(today, kind: primary))
                                .font(WidgetFont.bold(14))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 4)
                            Text(subtitle(today, primary: primary))
                                .font(WidgetFont.regular(10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                        }
                        .padding(.horizontal, 2)

                        WidgetMonthGridView(
                            monthAnchor: today,
                            today: today,
                            snapshot: entry.snapshot,
                            theme: theme,
                            compact: false,
                            expanded: true,
                            showTodayCircle: false,
                            strikePassedDays: strikePassedDays
                        )
                        .padding(.bottom, 4)
                        .frame(maxHeight: .infinity)
                    }
                }
                .padding(.bottom, 5)
                .frame(maxHeight: .infinity)
            }
            .padding(.top, 3)
        }
    }
}

// MARK: - #9 Agenda Command Center (.systemLarge — 344x344 pt on macOS)
// Fixed vertical budget with 14pt outer margins, counts next to Today, and interactive ‹ 1/N › paging.
struct AgendaCommandCenterView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 14) { theme in
            let today = entry.today
            let tomorrow = today.adding(1)
            let fa = entry.fa
            let primary = entry.primary
            let todayItems = entry.snapshot.items(on: today)
            let overdueItems = entry.snapshot.overdue
            let tomorrowItems = entry.snapshot.items(on: tomorrow)

            let eventsCount = todayItems.filter { $0.kind == .event }.count
            let tasksCount = todayItems.filter { $0.kind == .task }.count
            let showOverdueCard = !overdueItems.isEmpty
            let pageSize = showOverdueCard ? 4 : 5
            let totalPages = max(1, (todayItems.count + pageSize - 1) / pageSize)
            let safePage = min(max(0, entry.uiState.agendaPage(for: WidgetKindID.agendaCommandCenter)), totalPages - 1)
            let startIdx = safePage * pageSize
            let endIdx = min(todayItems.count, startIdx + pageSize)
            let visibleToday = startIdx < endIdx ? Array(todayItems[startIdx..<endIdx]) : []
            let remainingText = WidgetDateHelper.yearProgress(for: today, primary: primary, fa: fa).remainingText

            VStack(spacing: 6) {
                // Header with isolated BiDi secondary date
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: fa))
                            .font(WidgetFont.bold(13.5))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        HStack(spacing: 4) {
                            Text(WidgetDateHelper.secondaryDate(today, primary: primary))
                                .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                                .lineLimit(1)
                            Text("·")
                            Text(remainingText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .font(WidgetFont.regular(9.5))
                        .foregroundStyle(.secondary)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                    WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: false)
                }

                Divider().overlay(theme.divider)

                // Today Section Header: Today + counts on leading side, ‹ 1/N › paging on trailing side
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(fa ? "امروز" : "Today")
                            .font(WidgetFont.bold(10.5))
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
                            HStack(spacing: 4) {
                                Button(intent: StepWidgetAgendaPageIntent(delta: -1, pageCount: totalPages, widgetKind: WidgetKindID.agendaCommandCenter)) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 8, weight: .bold))
                                        .frame(width: 17, height: 17)
                                        .background(Circle().fill(theme.pillFill))
                                }
                                .buttonStyle(.plain)

                                Text("\(WidgetDateHelper.num(safePage + 1, fa: fa))/\(WidgetDateHelper.num(totalPages, fa: fa))")
                                    .font(WidgetFont.bold(9))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .fixedSize()

                                Button(intent: StepWidgetAgendaPageIntent(delta: 1, pageCount: totalPages, widgetKind: WidgetKindID.agendaCommandCenter)) {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 8, weight: .bold))
                                        .frame(width: 17, height: 17)
                                        .background(Circle().fill(theme.pillFill))
                                }
                                .buttonStyle(.plain)
                            }
                            .fixedSize()
                            .environment(\.layoutDirection, .leftToRight)
                        }
                    }

                    WidgetCard(theme: theme, cornerRadius: 12, paddingH: 9, paddingV: 6) {
                        if visibleToday.isEmpty {
                            Text(fa ? "امروز برنامه یا کاری ثبت نشده" : "No events or tasks today")
                                .font(WidgetFont.regular(10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        } else {
                            VStack(spacing: 4.5) {
                                ForEach(visibleToday) { item in
                                    WidgetAgendaRow(
                                        item: item,
                                        snapshot: entry.snapshot,
                                        theme: theme,
                                        fontSize: 10.5,
                                        metaSize: 9,
                                        interactive: true
                                    )
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                // Overdue Card (compact single row when overdue exists)
                if let firstOverdue = overdueItems.first {
                    let daysAgo = max(1, Int(round(today.noon.timeIntervalSince(firstOverdue.day.noon) / 86400)))
                    WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 5) {
                        WidgetAgendaRow(
                            item: firstOverdue,
                            snapshot: entry.snapshot,
                            theme: theme,
                            fontSize: 10,
                            metaSize: 8.5,
                            customMeta: overdueItems.count > 1
                                ? (fa ? "معوقه (+\(digits(overdueItems.count - 1)))" : "Overdue (+\(overdueItems.count - 1))")
                                : (fa ? "\(digits(daysAgo)) روز پیش" : "\(daysAgo)d ago"),
                            interactive: true
                        )
                    }
                }

                // Tomorrow Section
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(fa
                             ? "فردا · \(WidgetDateHelper.dayMonthShort(tomorrow, kind: primary))"
                             : "Tomorrow · \(WidgetDateHelper.dayMonthShort(tomorrow, kind: primary))")
                            .font(WidgetFont.bold(10))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(WidgetDateHelper.weekdayName(tomorrow, fa: fa))
                            .font(WidgetFont.regular(9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    WidgetCard(theme: theme, cornerRadius: 10, paddingH: 9, paddingV: 5) {
                        if let nextTom = tomorrowItems.first {
                            WidgetAgendaRow(
                                item: nextTom,
                                snapshot: entry.snapshot,
                                theme: theme,
                                fontSize: 10,
                                metaSize: 8.5,
                                customMeta: tomorrowItems.count > 1
                                    ? (fa ? "+\(digits(tomorrowItems.count - 1)) دیگر" : "+\(tomorrowItems.count - 1) more")
                                    : nil,
                                interactive: true
                            )
                        } else {
                            Text(fa ? "برای فردا برنامه‌ای ثبت نشده" : "Nothing scheduled tomorrow")
                                .font(WidgetFont.regular(9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                Divider().overlay(theme.divider)

                // Quick Deep-Link Footer
                HStack(spacing: 6) {
                    footerPill(fa ? "+ رویداد" : "+ Event", url: WidgetDeepLink.newItem(.event, today).url, theme: theme)
                    footerPill(fa ? "+ کار" : "+ Task", url: WidgetDeepLink.newItem(.task, today).url, theme: theme)
                    footerPill(fa ? "⇅ تبدیل تاریخ" : "⇅ Convert", url: WidgetDeepLink.convert(today).url, theme: theme)
                }
            }
        }
    }

    private func footerPill(_ title: String, url: URL, theme: WidgetTheme) -> some View {
        Link(destination: url) {
            Text(title)
                .font(WidgetFont.bold(9.5))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4.5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.pillFill))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - #18 Dual-Month 60-Day Planner (.systemLarge)
struct DualMonthPlannerView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 14) { theme in
            let today = entry.today
            let nextMonth = today.moveMonth(1, entry.primary)
            let fa = entry.fa
            let primary = entry.primary

            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    Text(WidgetDateHelper.dayMonthYearTitle(today, kind: primary))
                        .font(WidgetFont.bold(12))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(fa ? "· ۶۰ روز پیش‌رو" : "· 60-Day Planner")
                        .font(WidgetFont.regular(9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    WidgetWeatherPill(weather: entry.snapshot.weather, fa: fa, theme: theme, compact: true)
                }

                monthCard(anchor: today, today: today, primary: primary, theme: theme)
                    .frame(maxHeight: .infinity)

                monthCard(anchor: nextMonth, today: today, primary: primary, theme: theme)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func monthCard(anchor: CivilDay, today: CivilDay, primary: Calendar.Identifier, theme: WidgetTheme) -> some View {
        WidgetCard(theme: theme, cornerRadius: 12, paddingH: 9, paddingV: 6) {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Text(WidgetDateHelper.monthYearTitle(anchor, kind: primary))
                        .font(WidgetFont.bold(10.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(subtitle(anchor, primary: primary))
                        .font(WidgetFont.regular(8.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .environment(\.layoutDirection, primary == .persian ? .leftToRight : .rightToLeft)
                }

                WidgetMonthGridView(
                    monthAnchor: anchor,
                    today: today,
                    snapshot: entry.snapshot,
                    theme: theme,
                    compact: true,
                    dense: true,
                    showTodayCircle: false
                )
                .frame(maxHeight: .infinity)
            }
        }
    }
}

// MARK: - #19 Daily Time-Blocking Schedule (.systemLarge)
struct DailyTimeBlockingView: View {
    let entry: DalWidgetEntry

    var body: some View {
        WidgetContainerShell(entry: entry, deepLink: .today, padding: 12) { theme in
            let today = entry.today
            let fa = entry.fa
            let primary = entry.primary
            let events = entry.snapshot.events(on: today)
            let allDay = events.first { $0.start == nil }
            let timed = Array(events.filter { $0.start != nil }.prefix(3))
            let tasks = Array(entry.snapshot.tasks(on: today).prefix(2))
            let nowClock = WidgetDateHelper.clockString(entry.date, zone: entry.snapshot.timeZone, fa: fa)

            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(WidgetDateHelper.fullHeaderDate(today, kind: primary, fa: fa))
                            .font(WidgetFont.bold(13))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(fa ? "برنامه ساعتی امروز" : "Hourly Schedule")
                            .font(WidgetFont.regular(9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                    if let allDay {
                        HStack(spacing: 4) {
                            Circle().fill(theme.isMonochrome ? Color.primary : allDay.accentColor).frame(width: 6, height: 6)
                            Text(allDay.title)
                                .font(WidgetFont.bold(9.5))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: 115, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.pillFill))
                        .fixedSize()
                    }
                }

                WidgetCard(theme: theme, cornerRadius: 14, paddingH: 9, paddingV: 9) {
                    VStack(spacing: 8) {
                        // Live "Now" Line
                        HStack(spacing: 6) {
                            Text(nowClock)
                                .font(WidgetFont.bold(9.5))
                                .monospacedDigit()
                                .foregroundStyle(theme.holiday)
                                .frame(width: 34, alignment: .leading)
                                .environment(\.layoutDirection, .leftToRight)
                            Circle().fill(theme.holiday).frame(width: 6, height: 6)
                            Rectangle().fill(theme.holiday.opacity(0.75)).frame(height: 1.5)
                        }

                        if timed.isEmpty {
                            Spacer(minLength: 0)
                            Text(fa ? "رویداد زمان‌داری برای امروز ثبت نشده" : "No timed events scheduled today")
                                .font(WidgetFont.regular(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        } else {
                            ForEach(timed) { ev in
                                let startText = ev.start.map { WidgetDateHelper.clockString($0, zone: entry.snapshot.timeZone, fa: fa) } ?? ""
                                let endText = ev.start.map { WidgetDateHelper.clockString($0.addingTimeInterval(max(1800, ev.duration ?? 3600)), zone: entry.snapshot.timeZone, fa: fa) } ?? ""
                                let barColor = theme.isMonochrome ? Color.primary : ev.accentColor

                                HStack(spacing: 6) {
                                    Text(startText)
                                        .font(WidgetFont.regular(9.5))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .frame(width: 34, alignment: .leading)
                                        .environment(\.layoutDirection, .leftToRight)

                                    HStack(spacing: 7) {
                                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                            .fill(barColor)
                                            .frame(width: 3)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ev.title)
                                                .font(WidgetFont.bold(10.5))
                                                .lineLimit(1)
                                                .truncationMode(.tail)
                                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                            let source = ev.safeSourceLabel
                                            Text(source.isEmpty ? "\(startText) – \(endText)" : "\(startText) – \(endText) · \(source)")
                                                .font(WidgetFont.regular(8.5))
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.tail)
                                        }
                                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(barColor.opacity(theme.isMonochrome ? 0.12 : 0.15))
                                    )
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                // Bottom 2 Interactive Tasks
                HStack(spacing: 6) {
                    if tasks.isEmpty {
                        WidgetCard(theme: theme, cornerRadius: 9, paddingH: 8, paddingV: 6) {
                            Text(fa ? "همه کارهای امروز انجام شد ✓" : "All tasks done ✓")
                                .font(WidgetFont.regular(10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        ForEach(tasks) { item in
                            WidgetCard(theme: theme, cornerRadius: 9, paddingH: 8, paddingV: 6) {
                                WidgetAgendaRow(
                                    item: item,
                                    snapshot: entry.snapshot,
                                    theme: theme,
                                    fontSize: 10,
                                    showMeta: false,
                                    interactive: true
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
