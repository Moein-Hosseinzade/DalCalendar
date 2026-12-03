import SwiftUI

enum PickerPlacement {
    case left, below

    func layout(anchor: CGRect, visible: CGRect, content: CGSize, pointer: CGFloat)
        -> (frame: CGRect, contentOrigin: CGPoint, edge: NSRectEdge, offset: CGFloat) {
        let size: CGSize
        let origin: CGPoint
        let contentOrigin: CGPoint
        let edge: NSRectEdge
        switch self {
        case .left:
            size = CGSize(width:content.width + pointer,height:content.height)
            let left = anchor.minX - size.width >= visible.minX || anchor.maxX + size.width > visible.maxX
            origin = CGPoint(x:left ? anchor.minX - size.width : anchor.maxX,y:anchor.midY - size.height/2)
            edge = left ? .maxX : .minX
            contentOrigin = CGPoint(x:left ? 0 : pointer,y:0)
        case .below:
            size = CGSize(width:content.width,height:content.height + pointer)
            let below = anchor.minY - size.height >= visible.minY || anchor.maxY + size.height > visible.maxY
            origin = CGPoint(x:anchor.midX - size.width/2,y:below ? anchor.minY - size.height : anchor.maxY)
            edge = below ? .maxY : .minY
            contentOrigin = CGPoint(x:0,y:below ? 0 : pointer)
        }
        let frame = CGRect(x:max(visible.minX,min(origin.x,visible.maxX-size.width)),
                           y:max(visible.minY,min(origin.y,visible.maxY-size.height)),
                           width:size.width,height:size.height)
        let offset = self == .left
            ? min(max(anchor.midY - frame.minY,19),size.height-19)
            : min(max(anchor.midX - frame.minX,19),size.width-19)
        return (frame,contentOrigin,edge,offset)
    }
}

struct PickerPopover<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let placement: PickerPlacement
    var tintPill: Bool = false
    @ViewBuilder var content: () -> Content

    func makeNSView(context: Context) -> NSView { NSView() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func updateNSView(_ anchor: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.presentation = $isPresented
        guard isPresented else {
            coordinator.panel.dismiss()
            return
        }
        if let host = coordinator.host {
            host.rootView = content()
        } else {
            // Wait for the button's layout so the panel receives its final screen coordinates.
            DispatchQueue.main.async { [weak anchor, weak coordinator] in
                guard let anchor, let coordinator, coordinator.host == nil,
                      coordinator.presentation?.wrappedValue == true else { return }
                let host = NSHostingController(rootView:content())
                coordinator.host = host
                coordinator.panel.present(at:anchor,view:host.view,placement:placement,tintPill:tintPill) { [weak coordinator] in
                    coordinator?.host = nil
                    coordinator?.presentation?.wrappedValue = false
                }
            }
        }
    }

    static func dismantleNSView(_ anchor: NSView, coordinator: Coordinator) {
        coordinator.presentation = nil
        coordinator.panel.dismiss()
    }

    @MainActor final class Coordinator {
        fileprivate let panel = PickerPanel()
        var host: NSHostingController<Content>?
        var presentation: Binding<Bool>?
    }
}

@MainActor private final class PickerBackdropView: NSView {
    var pointerEdge: NSRectEdge = .maxY
    var pointerOffset: CGFloat = 0
    var pointerHeight: CGFloat = 9
    var isDark = false
    var tintPill = false

    override func draw(_ dirtyRect: NSRect) {
        let body = bounds.insetBy(dx:0.5,dy:0.5)
        guard body.width > pointerHeight, body.height > pointerHeight else { return }
        let r: CGFloat = 14
        let path = NSBezierPath()
        let rect: NSRect
        let tip = NSBezierPath()
        switch pointerEdge {
        case .maxX:
            let right = body.maxX - pointerHeight
            rect = NSRect(x:body.minX,y:body.minY,width:right - body.minX,height:body.height)
            tip.move(to:NSPoint(x:right - 1,y:pointerOffset - 8))
            tip.line(to:NSPoint(x:body.maxX,y:pointerOffset))
            tip.line(to:NSPoint(x:right - 1,y:pointerOffset + 8))
        case .minX:
            let left = body.minX + pointerHeight
            rect = NSRect(x:left,y:body.minY,width:body.maxX - left,height:body.height)
            tip.move(to:NSPoint(x:left + 1,y:pointerOffset - 8))
            tip.line(to:NSPoint(x:body.minX,y:pointerOffset))
            tip.line(to:NSPoint(x:left + 1,y:pointerOffset + 8))
        case .minY:
            let bottom = body.minY + pointerHeight
            rect = NSRect(x:body.minX,y:bottom,width:body.width,height:body.maxY - bottom)
            tip.move(to:NSPoint(x:pointerOffset - 8,y:bottom + 1))
            tip.line(to:NSPoint(x:pointerOffset,y:body.minY))
            tip.line(to:NSPoint(x:pointerOffset + 8,y:bottom + 1))
        default:
            let top = body.maxY - pointerHeight
            rect = NSRect(x:body.minX,y:body.minY,width:body.width,height:top - body.minY)
            tip.move(to:NSPoint(x:pointerOffset - 8,y:top - 1))
            tip.line(to:NSPoint(x:pointerOffset,y:body.maxY))
            tip.line(to:NSPoint(x:pointerOffset + 8,y:top - 1))
        }
        tip.close()
        path.appendRoundedRect(rect,xRadius:r,yRadius:r)

        let fillColor: NSColor
        if tintPill {
            fillColor = isDark
                ? NSColor(srgbRed:0.169,green:0.184,blue:0.231,alpha:1)
                : NSColor(srgbRed:0.945,green:0.961,blue:0.976,alpha:1)
        } else {
            fillColor = isDark
                ? NSColor(srgbRed:0.137,green:0.149,blue:0.188,alpha:1)
                : NSColor.white
        }
        let strokeColor = isDark
            ? NSColor(srgbRed:0.192,green:0.208,blue:0.259,alpha:1)
            : NSColor(srgbRed:0.886,green:0.910,blue:0.941,alpha:1)

        fillColor.setFill()
        path.fill()
        tip.fill()
        strokeColor.setStroke()
        path.lineWidth = 1
        path.stroke()
        // Cover the stroke seam under the pointer base so the arrow merges seamlessly.
        fillColor.setFill()
        tip.fill()
    }
}

@MainActor private final class PickerPanel: NSPanel {
    private var onDismiss: (() -> Void)?
    private var localClick: Any?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        setAccessibilityRole(.popover)
    }

    func present(at anchor: NSView, view: NSView, placement: PickerPlacement, tintPill: Bool = false, onDismiss: @escaping () -> Void) {
        guard let parent = anchor.window, let screen = parent.screen, !anchor.visibleRect.isEmpty else {
            onDismiss()
            return
        }
        self.onDismiss = onDismiss
        appearance = parent.effectiveAppearance

        let button = parent.convertToScreen(anchor.convert(anchor.bounds,to:nil))
        let fit = view.fittingSize
        let size = CGSize(width:ceil(fit.width),height:ceil(fit.height))
        let backdrop = PickerBackdropView()
        let layout = placement.layout(anchor:button,visible:screen.visibleFrame,content:size,pointer:backdrop.pointerHeight)
        backdrop.pointerEdge = layout.edge
        backdrop.pointerOffset = layout.offset
        backdrop.isDark = parent.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        backdrop.tintPill = tintPill
        backdrop.frame = CGRect(origin:.zero,size:layout.frame.size)
        let container = NSView(frame:backdrop.frame)
        container.addSubview(backdrop)
        view.frame = CGRect(origin:layout.contentOrigin,size:size)
        container.addSubview(view)
        contentView = container
        setFrame(layout.frame,display:false)
        backdrop.needsDisplay = true
        invalidateShadow()
        parent.addChildWindow(self,ordered:.above)
        makeKeyAndOrderFront(nil)
        localClick = NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown,.scrollWheel]) { [weak self, weak anchor] event in
            if let self, event.window !== self {
                // Let a second click on the anchor run its own toggle.
                if event.type != .scrollWheel, let anchor, let window = anchor.window,
                   let point = event.window?.convertPoint(toScreen:event.locationInWindow),
                   window.convertToScreen(anchor.convert(anchor.bounds,to:nil)).contains(point) { return event }
                self.dismiss()
            }
            return event
        }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    override func resignKey() {
        super.resignKey()
        if isVisible { dismiss() }
    }

    func dismiss() {
        guard let onDismiss else { return }
        self.onDismiss = nil
        if let localClick { NSEvent.removeMonitor(localClick); self.localClick = nil }
        parent?.removeChildWindow(self)
        orderOut(nil)
        contentView = nil
        onDismiss()
    }
}
