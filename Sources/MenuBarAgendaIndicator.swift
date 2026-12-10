import AppKit

struct AgendaIndicatorSummary: Equatable {
    let events: Int
    let tasks: Int
    let unfinishedTasks: Int

    init(_ items: [AgendaItem]) {
        events = items.count { $0.kind == .event }
        tasks = items.count - events
        unfinishedTasks = items.count { $0.kind == .task && !$0.done }
    }

    var total: Int { events + tasks }
}

enum MenuBarAgendaIndicator: String, CaseIterable, Codable {
    case off, blueDot, amberDot, hollowRing, doubleDot, bell, calendarDot, checkCircle, countBadge, flag, calendarCheck

    private static let amber = NSColor(srgbRed:1,green:0.68,blue:0.14,alpha:1)

    func title(persian: Bool) -> String {
        switch self {
        case .off: persian ? "خاموش" : "Off"
        case .blueDot: persian ? "نقطهٔ آبی" : "Blue dot"
        case .amberDot: persian ? "نقطهٔ کهربایی" : "Amber dot"
        case .hollowRing: persian ? "حلقه" : "Hollow ring"
        case .doubleDot: persian ? "نقطه‌های آبی و کهربایی" : "Blue and amber dots"
        case .bell: persian ? "زنگ" : "Bell outline"
        case .calendarDot: persian ? "تقویم با نقطه" : "Calendar dot"
        case .checkCircle: persian ? "تیک در دایره" : "Check circle"
        case .countBadge: persian ? "نشان تعداد" : "Count badge"
        case .flag: persian ? "پرچم" : "Flag"
        case .calendarCheck: persian ? "تقویم با تیک" : "Calendar check"
        }
    }

    func taskCount(for summary: AgendaIndicatorSummary) -> Int {
        self == .doubleDot ? summary.unfinishedTasks : summary.tasks
    }

    static let additionalDateSpacing: CGFloat = 4
    private static let pickerIconSlotWidth: CGFloat = 14
    private static let pickerTitleSpacing: CGFloat = 7

    @MainActor func statusImage(for summary: AgendaIndicatorSummary, persian: Bool) -> NSImage? {
        guard let glyph = image(for:summary,persian:persian) else { return nil }
        let gap = Self.additionalDateSpacing
        return Self.paddedImage(glyph,width:glyph.size.width + gap,originX:gap)
    }

    /// Pads picker icons into a uniform horizontal slot with spacing between the icon and item title.
    @MainActor func pickerImage(for summary: AgendaIndicatorSummary, persian: Bool) -> NSImage? {
        let offGlyph = NSImage(systemSymbolName:"circle.slash",accessibilityDescription:nil)
        guard let glyph = image(for:summary,persian:persian) ?? offGlyph else { return nil }
        let slotWidth = max(Self.pickerIconSlotWidth,glyph.size.width)
        let totalWidth = slotWidth + Self.pickerTitleSpacing
        let centerInset = (slotWidth - glyph.size.width) / 2
        let originX = persian ? Self.pickerTitleSpacing + centerInset : centerInset
        return Self.paddedImage(glyph,width:totalWidth,originX:originX)
    }

    @MainActor private static func paddedImage(_ glyph: NSImage, width: CGFloat, originX: CGFloat) -> NSImage {
        let size = NSSize(width:width,height:glyph.size.height)
        let padded = NSImage(size:size,flipped:false) { _ in
            glyph.draw(in:NSRect(origin:NSPoint(x:originX,y:0),size:glyph.size))
            return true
        }
        padded.isTemplate = glyph.isTemplate
        return padded
    }

    @MainActor func image(for summary: AgendaIndicatorSummary, persian: Bool) -> NSImage? {
        let tasks = taskCount(for:summary)
        guard self != .off, summary.events + tasks > 0 else { return nil }
        switch self {
        case .off: return nil
        case .blueDot: return Self.dots([.systemBlue])
        case .amberDot: return Self.dots([Self.amber])
        case .doubleDot:
            let colors: [NSColor?] = [summary.events > 0 ? .systemBlue : nil,tasks > 0 ? Self.amber : nil]
            return Self.dots(colors.compactMap { $0 })
        case .hollowRing: return Self.symbol("circle",size:9)
        case .bell: return Self.symbol("bell")
        case .checkCircle: return Self.symbol("checkmark.circle")
        case .calendarCheck: return Self.symbol("calendar.badge.checkmark")
        case .flag:
            return Self.symbol("flag.fill")?.withSymbolConfiguration(.init(paletteColors:[Self.amber]))
        case .calendarDot:
            return NSImage(size:NSSize(width:14,height:14),flipped:false) { _ in
                let outline = NSBezierPath(roundedRect:NSRect(x:1.5,y:1.5,width:11,height:10),xRadius:2,yRadius:2)
                outline.move(to:NSPoint(x:4,y:10)); outline.line(to:NSPoint(x:4,y:13))
                outline.move(to:NSPoint(x:10,y:10)); outline.line(to:NSPoint(x:10,y:13))
                NSColor.labelColor.setStroke()
                outline.lineWidth = 1.3
                outline.stroke()
                NSColor.systemBlue.setFill()
                NSBezierPath(ovalIn:NSRect(x:5,y:4,width:4,height:4)).fill()
                return true
            }
        case .countBadge:
            let count = min(summary.total,99)
            let label = (persian ? digits(count) : String(count)) + (summary.total > 99 ? "+" : "")
            let font = NSFont(name:"Vazirmatn-Bold",size:10) ?? .systemFont(ofSize:10,weight:.bold)
            let text = NSAttributedString(string:label,attributes:[.font:font,.foregroundColor:NSColor.white])
            let size = NSSize(width:max(14,ceil(text.size().width)+6),height:14)
            return NSImage(size:size,flipped:false) { _ in
                NSColor.systemBlue.setFill()
                NSBezierPath(roundedRect:NSRect(origin:.zero,size:size),xRadius:7,yRadius:7).fill()
                text.draw(at:NSPoint(x:(size.width-text.size().width)/2,y:(size.height-text.size().height)/2))
                return true
            }
        }
    }

    private static func symbol(_ name: String, size: CGFloat = 13) -> NSImage? {
        NSImage(systemSymbolName:name,accessibilityDescription:nil)?
            .withSymbolConfiguration(.init(pointSize:size,weight:.medium))
    }

    private static func dots(_ colors: [NSColor]) -> NSImage {
        if colors.count == 2 {
            // Stack vertically (amber on top, blue below), shifted 1pt upward without clipping.
            return NSImage(size:NSSize(width:6,height:16),flipped:false) { _ in
                colors[0].setFill()
                NSBezierPath(ovalIn:NSRect(x:0,y:2,width:6,height:6)).fill()
                colors[1].setFill()
                NSBezierPath(ovalIn:NSRect(x:0,y:10,width:6,height:6)).fill()
                return true
            }
        }
        return NSImage(size:NSSize(width:6,height:14),flipped:false) { _ in
            for color in colors {
                color.setFill()
                NSBezierPath(ovalIn:NSRect(x:0,y:4,width:6,height:6)).fill()
            }
            return true
        }
    }
}
