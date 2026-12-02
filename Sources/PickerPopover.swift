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
                coordinator.panel.present(at:anchor,view:host.view,placement:placement) { [weak coordinator] in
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

    func present(at anchor: NSView, view: NSView, placement: PickerPlacement, onDismiss: @escaping () -> Void) {
        guard let parent = anchor.window, let screen = parent.screen, !anchor.visibleRect.isEmpty else {
            onDismiss()
            return
        }
        self.onDismiss = onDismiss
        appearance = parent.effectiveAppearance

        let button = parent.convertToScreen(anchor.convert(anchor.bounds,to:nil))
        let fit = view.fittingSize
        let size = CGSize(width:ceil(fit.width),height:ceil(fit.height))
        let glass = PopupGlass()
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        let layout = placement.layout(anchor:button,visible:screen.visibleFrame,content:size,pointer:glass.pointerHeight)
        glass.pointerEdge = layout.edge
        glass.pointerOffset = layout.offset
        glass.frame = CGRect(origin:.zero,size:layout.frame.size)
        let container = NSView(frame:glass.frame)
        container.addSubview(glass)
        view.frame = CGRect(origin:layout.contentOrigin,size:size)
        container.addSubview(view)
        contentView = container
        setFrame(layout.frame,display:false)
        glass.updateShape()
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
