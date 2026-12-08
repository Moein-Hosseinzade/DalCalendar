import AppKit
import SwiftUI

@main struct PopupPlacementChecks {
    @MainActor static func main() {
        // Right-edge status item, and a secondary screen to the left and below the main screen.
        let displays = [
            CGRect(x:0,y:65,width:1440,height:802),
            CGRect(x:-1280,y:-342,width:1280,height:744),
            CGRect(x:0,y:1000,width:1024,height:510)
        ]
        let o = Options(checkpoint:true)
        let a = Agenda(file:nil)
        let day = CivilDay(2026,12,23) // ۲ دی ۱۴۰۵, the date in the report
        for screen in displays {
            for x in [screen.minX+5, screen.midX, screen.maxX-32] {
                let button = CGRect(x:x,y:screen.maxY+1,width:24,height:22)
                let p = MenuPopupPlacement(button:button,visible:screen)
                for h in [368,482,712,1200,403] {
                    let f = p.frame(for:CGSize(width:358,height:h))
                    precondition(screen.contains(f) && f.maxY == screen.maxY && f.maxY <= button.minY)
                    precondition(abs(f.minX + p.pointerX(in:f) - button.midX) <= 12)
                }
            }
            for scale in [CGFloat(1),2] {
                let button = CGRect(x:screen.midX,y:screen.maxY-0.25,width:24,height:22)
                let p = MenuPopupPlacement(button:button,visible:screen,scale:scale)
                let compact = p.frame(for:CGSize(width:358,height:345))
                let expanded = p.frame(for:CGSize(width:358,height:481))
                var previous = compact
                for sample in 0...60 {
                    let height = compact.height + (expanded.height-compact.height)*CGFloat(sample)/60
                    let frame = p.frame(expanded,atHeight:height)
                    precondition(frame.maxY == compact.maxY && frame.minX == compact.minX)
                    precondition(frame.minY*scale == (frame.minY*scale).rounded())
                    precondition(frame.height >= previous.height && screen.contains(frame))
                    previous = frame
                }
                precondition(previous == expanded)
            }
            let content = CGSize(width:260,height:244)
            let anchor = CGRect(x:screen.midX,y:screen.midY,width:90,height:24)
            let date = PickerPlacement.left.layout(anchor:anchor,visible:screen,content:content,pointer:9)
            precondition(screen.contains(date.frame) && date.frame.maxX == anchor.minX && date.edge == .maxX)
            let timeContent = CGSize(width:344,height:136)
            let time = PickerPlacement.below.layout(anchor:anchor,visible:screen,content:timeContent,pointer:9)
            precondition(screen.contains(time.frame) && time.frame.maxY == anchor.minY && time.edge == .maxY)

            let nearEdge = CGRect(x:screen.minX+5,y:screen.minY+5,width:90,height:24)
            let right = PickerPlacement.left.layout(anchor:nearEdge,visible:screen,content:content,pointer:9)
            precondition(screen.contains(right.frame) && right.frame.minX == nearEdge.maxX && right.edge == .minX)
            let above = PickerPlacement.below.layout(anchor:nearEdge,visible:screen,content:timeContent,pointer:9)
            precondition(screen.contains(above.frame) && above.frame.minY == nearEdge.maxY && above.edge == .minY)

            let p = MenuPopupPlacement(button:CGRect(x:screen.midX,y:screen.maxY,width:28,height:24),visible:screen)
            let limit = p.availableHeight - p.pointerHeight
            for n in 0..<35 {
                let title = n == 0 ? "Very long agenda event title that wraps across multiple lines without truncation in the calendar popup" : "Agenda item \(n)"
                a.put(AgendaItem(title:title,date:day))
            }
            let actual = CalendarPanel(o,a,limit:limit,initialDay:day,prefs:{},edit:{_ in})
            let renderer = ImageRenderer(content:actual.fixedSize())
            guard let size = renderer.cgImage else { preconditionFailure("Could not render busy agenda") }
            precondition(CGFloat(size.height) <= limit,"Agenda exceeds screen height")
            precondition(size.width == 358)
        }
        let popupRect = CGRect(x:100,y:200,width:358,height:420)
        let anchorRect = CGRect(x:260,y:625,width:28,height:22)
        let insidePoint = CGPoint(x:150,y:300)
        let anchorPoint = CGPoint(x:270,y:635)
        let outsidePoint = CGPoint(x:20,y:20)
        precondition(!MenuPopupPlacement.shouldDismissOnClick(at:outsidePoint,popupFrame:popupRect,anchorFrame:anchorRect,keepOpen:true))
        precondition(!MenuPopupPlacement.shouldDismissOnClick(at:insidePoint,popupFrame:popupRect,anchorFrame:anchorRect,keepOpen:false))
        precondition(!MenuPopupPlacement.shouldDismissOnClick(at:anchorPoint,popupFrame:popupRect,anchorFrame:anchorRect,keepOpen:false))
        precondition(MenuPopupPlacement.shouldDismissOnClick(at:outsidePoint,popupFrame:popupRect,anchorFrame:anchorRect,keepOpen:false))

        // Keyboard navigation on Azar 1405 (2026-12-03 = 12 Azar 1405).
        let azar12 = CivilDay(2026,12,3)
        let azar5 = CalendarGridNavigation.nextDay(from:azar12,today:azar12,primary:.persian,key:.up)
        precondition(azar5 == CivilDay(2026,11,26))
        // First row Up moves to previous month, same weekday column (5 Azar -> 28 Aban).
        let aban28 = CalendarGridNavigation.nextDay(from:azar5,today:azar12,primary:.persian,key:.up)
        precondition(aban28 == CivilDay(2026,11,19) && aban28.parts(.persian).month == 8 && aban28.parts(.persian).day == 28 && aban28.parts(.persian).weekday == azar5.parts(.persian).weekday)
        // Up onto dimmed cell (7 Azar -> 30 Aban) switches to previous month.
        let azar7 = CivilDay(2026,11,28)
        let aban30 = CalendarGridNavigation.nextDay(from:azar7,today:azar12,primary:.persian,key:.up)
        precondition(aban30 == CivilDay(2026,11,21) && aban30.parts(.persian).month == 8 && aban30.parts(.persian).day == 30)
        // Down onto dimmed cell (26 Azar -> 3 Dey) and last row Down (28 Azar -> 5 Dey) move to next month, same column.
        let azar26 = CivilDay(2026,12,17)
        let dey3 = CalendarGridNavigation.nextDay(from:azar26,today:azar12,primary:.persian,key:.down)
        precondition(dey3 == CivilDay(2026,12,24) && dey3.parts(.persian).month == 10 && dey3.parts(.persian).day == 3)
        let azar28 = CivilDay(2026,12,19)
        let dey5 = CalendarGridNavigation.nextDay(from:azar28,today:azar12,primary:.persian,key:.down)
        precondition(dey5 == CivilDay(2026,12,26) && dey5.parts(.persian).month == 10 && dey5.parts(.persian).day == 5 && dey5.parts(.persian).weekday == azar28.parts(.persian).weekday)
        // Left = visually left (+1 day), wrapping last day of month -> first day of next month.
        precondition(CalendarGridNavigation.nextDay(from:azar12,today:azar12,primary:.persian,key:.left) == CivilDay(2026,12,4))
        let azar30 = CivilDay(2026,12,21)
        let dey1 = CalendarGridNavigation.nextDay(from:azar30,today:azar12,primary:.persian,key:.left)
        precondition(dey1 == CivilDay(2026,12,22) && dey1.parts(.persian).month == 10 && dey1.parts(.persian).day == 1)
        // Right = visually right (-1 day), wrapping first day of month -> last day of previous month.
        precondition(CalendarGridNavigation.nextDay(from:azar12,today:azar12,primary:.persian,key:.right) == CivilDay(2026,12,2))
        let azar1 = CivilDay(2026,11,22)
        precondition(CalendarGridNavigation.nextDay(from:azar1,today:azar12,primary:.persian,key:.right) == aban30)
        // Enter jumps back to today.
        precondition(CalendarGridNavigation.nextDay(from:dey3,today:azar12,primary:.persian,key:.enter) == azar12)

        print("Popup top stays below the menu bar across opening, growth, shrinking, and three screen layouts. Date and time pickers prefer the left and bottom edges; busy ۲ دی agenda fits; outside-click dismiss policy and keyboard grid navigation verified.")
    }
}
