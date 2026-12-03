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
            for n in 0..<35 { a.put(AgendaItem(title:"Agenda item \(n)",date:day)) }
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
        print("Popup top stays below the menu bar across opening, growth, shrinking, and three screen layouts. Date and time pickers prefer the left and bottom edges; busy ۲ دی agenda fits; outside-click dismiss policy verified.")
    }
}
