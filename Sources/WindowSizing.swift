import SwiftUI

/// Measure the form at its final layout size, independent of the animated viewport.
struct FittedWindow<Header: View, Fields: View, Footer: View>: View {
    let width: CGFloat
    let bodyLimit: CGFloat
    var spacing: CGFloat = 0
    var inset: CGFloat = 0
    var scrollIdentity: AnyHashable? = nil
    let onSize: (CGSize, Bool) -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let fields: () -> Fields
    @ViewBuilder let footer: () -> Footer

    @State private var initialFieldsHeight: CGFloat?
    @State private var chromeHeight: CGFloat?

    var body: some View {
        VStack(spacing:spacing) {
            header()
            ScrollView {
                fields()
                    .fixedSize(horizontal:false,vertical:true)
                    .onGeometryChange(for:CGFloat.self) { ceil($0.size.height) } action:{ height in
                        if let chromeHeight {
                            onSize(CGSize(width:width,height:chromeHeight + min(height,bodyLimit)),false)
                        } else {
                            initialFieldsHeight = height
                        }
                    }
            }
            .frame(height:chromeHeight == nil ? min(initialFieldsHeight ?? bodyLimit,bodyLimit) : nil)
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .id(scrollIdentity)
            footer()
        }
        .padding(inset).frame(width:width)
        .fixedSize(horizontal:false,vertical:chromeHeight == nil)
        .onGeometryChange(for:CGSize?.self) { proxy in
            chromeHeight == nil && initialFieldsHeight != nil ? proxy.size : nil
        } action:{ size in
            guard let size, let initialFieldsHeight else { return }
            DispatchQueue.main.async {
                guard chromeHeight == nil, let latest = self.initialFieldsHeight else { return }
                let chrome = ceil(size.height) - min(initialFieldsHeight,bodyLimit)
                chromeHeight = chrome
                onSize(CGSize(width:width,height:chrome + min(latest,bodyLimit)),true)
            }
        }
    }
}

@MainActor final class WindowHeightTransition {
    private var animation: Task<Void, Never>?
    private var destination: CGFloat?

    func cancel() {
        animation?.cancel()
        animation = nil
        destination = nil
    }

    func resize(from current: CGFloat, to target: CGFloat, apply: @escaping (CGFloat) -> Void) {
        guard target != destination else { return }
        cancel()
        guard current != target else { return }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        destination = target
        animation = Task { [weak self] in
            if reduceMotion {
                apply(target)
                self?.cancel()
                return
            }
            let start = ProcessInfo.processInfo.systemUptime
            let duration = 0.34
            while !Task.isCancelled {
                let progress = min((ProcessInfo.processInfo.systemUptime - start) / duration,1)
                if progress == 1 {
                    apply(target)
                    self?.cancel()
                    return
                }
                let eased = progress * progress * (3 - 2 * progress)
                apply(current + (target - current) * eased)
                do { try await Task.sleep(for:.milliseconds(16)) }
                catch { return }
            }
        }
    }
}
