import Foundation

@main struct CalendarChecks {
    static func main() {
        // Borkowski (1996), Section 1. This cycle is valid across the test window.
        let leaps: Set<Int> = [1,5,9,13,17,22,26,30]
        let first = CivilDay(1976,11,30), last = CivilDay(2076,11,30)
        var date = CivilDay(1996,3,20)
        for y in 1355..<1375 { date = date.adding(leaps.contains(y % 33) ? -366 : -365) }
        var checked = 0
        for y in 1355...1455 {
            for m in 1...12 {
                let length = m <= 6 ? 31 : (m == 12 && !leaps.contains(y % 33) ? 29 : 30)
                for d in 1...length {
                    if date >= first && date <= last {
                        let p = date.parts(.persian)
                        precondition(p.year == y && p.month == m && p.day == d,date.iso)
                        checked += 1
                    }
                    date = date.adding(1)
                }
            }
        }
        precondition(checked == 36526)
        let checkpoint = CivilDay(2026,11,30)
        let grid = checkpoint.grid(.persian)
        precondition(grid.count == 35 && grid[9] == checkpoint)
        precondition(grid[0].parts(.gregorian).weekday == 7)
        precondition(heading(checkpoint,.persian) == "آذر ۱۴۰۵")
        precondition(subtitle(checkpoint,primary:.persian) == "Nov - Dec 2026")
        precondition(!occasions(checkpoint).contains { $0.holiday })
        precondition(occasions(CivilDay(2026,12,23)).contains { $0.holiday && $0.religious })
        precondition(CivilDay(2027,3,21).yearProgress(.persian).fraction == 0)
        let decFirst = CivilDay(2026,12,1)
        let gregorian = decFirst.yearProgress(.gregorian)
        precondition(gregorian.remaining == 31 && (gregorian.fraction * 100).rounded() == 92)
        precondition(decFirst.yearProgress(.persian).remaining == 110)
        let english = Locale(identifier:"en_US")
        precondition(decFirst.todayLabel(.gregorian,locale:english) == "Tue, Dec 1, 2026")
        precondition(decFirst.todayLabel(.persian,locale:english) == "سه‌شنبه ۱۰ آذر ۱۴۰۵")
        precondition(CivilDay(2028,1,1).yearProgress(.gregorian).remaining == 366)
        precondition(CivilDay(2028,2,29).yearProgress(.gregorian).remaining == 307)
        precondition(CivilDay(2028,12,31).yearProgress(.gregorian).remaining == 1)
        let formats = MenuBarDateFormat.allCases
        precondition(formats.map { $0.display(decFirst,primary:.gregorian) } ==
            ["1","Dec 1","2026/12/01","Tue 1","Tue Dec 1","Tue, Dec 1, 2026","Dec 1 · ۱۰ آذر"])
        precondition(formats.map { $0.display(decFirst,primary:.persian) } ==
            ["۱۰","۱۰ آذر","۱۴۰۵/۰۹/۱۰","سه‌شنبه ۱۰","سه‌شنبه ۱۰ آذر","سه‌شنبه ۱۰ آذر ۱۴۰۵","۱۰ آذر · Dec 1"])
        print("36,526 civil dates matched; reference grid, holiday and Nowruz checks passed.")
    }
}
