# DalCalendar

**Persian and Gregorian dates, tasks, and events in your Mac’s menu bar.**

See what’s on today, plan a recurring task, or convert a date without opening a full calendar window. DalCalendar works offline with a local agenda and optionally syncs with macOS Calendar (including Google, iCloud, and other Internet Accounts) and macOS Reminders.

![DalCalendar’s translucent calendar popup with Persian and Gregorian dates and a daily agenda against a midnight-blue desktop](images/calendar-mockup.png)

*Product mockup based on the DalCalendar interface.*

**Version 1.4.0 · build 55**

Requires **macOS 27 or later** on an **Apple silicon Mac**.

[GitHub Releases](https://github.com/mrkheradmand/DalCalendar/releases) · [Release notes](CHANGELOG.md)

## Install DalCalendar

1. Download the `.dmg` from [GitHub Releases](https://github.com/mrkheradmand/DalCalendar/releases). If you’re updating, quit DalCalendar first.
2. Open the `.dmg` and drag **DalCalendar.app** into **Applications**. If you downloaded a `.zip`, unzip it first and move the app into **Applications**.
3. Open **DalCalendar** from **Applications**, then click the date in your menu bar.

**If macOS blocks the first launch:** After trying to open DalCalendar, go to **System Settings → Privacy & Security** and click **Open Anyway**. Only do this for a copy you downloaded from the project’s GitHub Releases page. [Apple’s instructions](https://support.apple.com/en-us/102445)

The disk image also includes [the installation note](Install.txt), which has a Terminal alternative.

## Get started

- Click the menu-bar date again or press **Esc** to close the popup. Clicking elsewhere on the desktop leaves the popup open.
- Select a day and click **+** to add a task or event. To start with today’s date, right-click the menu-bar date and choose **New Task or Event**. The same menu offers **Convert Date**, **About**, **Settings**, **Check for Updates** when enabled, and **Quit**.

## Browse dates and see what’s planned

- **Two calendars in one grid.** Make Persian (Solar Hijri) or Gregorian primary, and show or hide the matching date in the other calendar. Use the month arrows or keyboard arrow keys (when the popup is active) to browse dates, and press **Return / Enter** or click the header to return to today.
- **Agenda at a glance.** Select any day to see its items. A blue dot under a date means there’s an event. An amber dot means there’s an unchecked task. A day with both shows both dots. Complete the last unchecked task and the amber dot disappears.
- **Today, tomorrow, and overdue.** When viewing today, glance at tomorrow’s agenda and click **Overdue** to expand older unchecked tasks. Click an item to edit it, or use the circle next to a task to check or uncheck it.
- **Year progress.** The header date, frosted countdown card, and progress bar follow your primary calendar. Persian counts down to **Nowruz**, and Gregorian counts down to **January 1**. Choose from 20 colors and optionally enable **Dark countdown background** or **Dark month grid** under **Settings → Calendars → Date display**.
- **Holidays and observances.** Show Iranian national, cultural, and religious names, and choose U.S. or Canadian holiday coverage or follow your Mac’s region. Bundled dates cover Iranian public holidays and selected observances for **1405**, selected U.S. and Canadian dates for **2026**, and **January 1, 2027**. Selected later lunar dates are labeled as estimates.

## Plan tasks and events

![DalCalendar’s Persian task editor, with a date picker to its left and hour and minute choices below the time control](images/editor-mockup.png)

*Product mockup showing the date and time pickers together for comparison.*

| Feature | How to use it |
| --- | --- |
| **Tasks and events** | Give an item a subject and date. Events can be all-day or timed. Click an existing item to edit or delete it. |
| **Date and time pickers** | Choose a date in a glass popover beside the date button. Click a time to choose an hour and minute, then set AM or PM. |
| **Reminders** | Choose a time on the same date for a task or all-day event. Timed events can alert you at the start or beforehand. Allow DalCalendar notifications in macOS to receive reminders. |
| **Repeating items** | Choose **Daily**, **Weekly**, **Monthly**, or **Yearly**. End a series on a date or let it continue. For shorter months, use the last valid day or skip that occurrence. |
| **Series edits** | Apply an edit or deletion to one occurrence, that occurrence and future ones, or the entire series. Check off a repeating task one occurrence at a time. |

## Customize your menu bar

Go to **Settings → Calendars → Menu bar**. The preview updates as you change the format or indicator.

- **Date format.** Choose day only, month and day, numeric year/month/day, weekday and day, weekday with month and day, full date with weekday, or both calendars. For example, the full Persian date reads **سه‌شنبه ۱۰ آذر ۱۴۰۵**.
- **Today’s agenda indicator.** The default **Blue and amber dots** style shows blue for events and amber for unchecked tasks. The amber dot returns if you uncheck a task for today. Other styles include a single blue or amber dot, hollow ring, bell, calendar dot, check circle, count badge, flag, and calendar check. Select **Off** to hide it.
- **Language, appearance, and time zone.** Use Persian or English, light or dark appearance, or follow your Mac. Use your Mac’s time zone or choose Tehran. **Open at Login** is under **Settings → General**.

## Convert a date

Right-click the menu-bar date and choose **Convert Date**. Enter a date as **year/month/day** or use **Pick date**. The **From** and **To** cards show the conversion direction. Use the swap button to reverse it while keeping the same day, then select **Copy** to copy the result.

## Sync, back up, and export

- **macOS Calendar & Reminders.** In **Settings → Data**, enable **macOS Calendar** and/or **macOS Reminders** to show events from any account configured in macOS *System Settings → Internet Accounts* (such as Google, iCloud, or Exchange) alongside your local agenda. Toggle individual calendars or reminder lists on or off, set a default destination for new items, or pick a specific account calendar per item in the editor. Read-only calendars stay read-only, recurring macOS Calendar events prompt whether to apply edits or deletions to this occurrence or this and future occurrences, and local repeating series stay on your Mac. If an app update resets macOS privacy permissions, DalCalendar automatically re-requests access on launch and offers a one-click **Re-authorize** button in **Settings → Data**.
- **Back up and restore.** Use **Back Up** to save your local (“On this Mac”) agenda and supported preferences to JSON. **Restore** replaces only your local agenda and preferences without touching macOS Calendar or Reminders.
- **Export.** Export local (“On this Mac”) tasks as **CSV** and events as **ICS** from **Settings → Data**.
- **Updates and version.** **Settings → Updates** checks GitHub Releases at launch and daily. When a newer release is available, DalCalendar displays an update popup (with a **View Release Notes** window and a **Don’t show again until the next update** option), a badge in the calendar header, and an amber dot next to **Update Available** in the menu-bar right-click menu. Use **Check** for a manual check, or turn off **Check for updates** to stop both. **About** shows the installed version and credits.
