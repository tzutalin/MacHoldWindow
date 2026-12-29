import AppKit

/// Hover labels that work while HoldWindow is not the active app (AppKit's own
/// tooltips only appear in the active app, and HoldWindow almost never is).
/// Nested areas are supported: the most recently entered one wins, and leaving it
/// falls back to the area underneath (a button inside the bar).
@MainActor
enum HoverTip {
    private static var hovered: [Owner] = []
    private static var showWork: DispatchWorkItem?
    private static let panel = TipPanel()

    /// Shows `text()` after a short hover over `view`. `text` is read each time, so it
    /// can reflect current state (pinned or not, hosting or empty).
    static func attach(to view: NSView, text: @escaping @MainActor () -> String) {
        let owner = Owner(view: view, text: text)
        view.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: owner, userInfo: nil))
        objc_setAssociatedObject(view, &Owner.key, owner, .OBJC_ASSOCIATION_RETAIN)
    }

    /// Hides any visible tip (e.g. once a click or drag starts).
    static func dismiss() {
        showWork?.cancel()
        panel.orderOut(nil)
    }

    fileprivate static func entered(_ o: Owner) {
        hovered.removeAll { $0 === o }
        hovered.append(o)
        refresh()
    }

    fileprivate static func exited(_ o: Owner) {
        hovered.removeAll { $0 === o }
        refresh()
    }

    private static func refresh() {
        showWork?.cancel()
        guard let top = hovered.last, top.view?.window?.isVisible == true else {
            panel.orderOut(nil); return
        }
        if panel.isVisible {
            show(top)  // already showing a tip: switch at once
        } else {
            let work = DispatchWorkItem { MainActor.assumeIsolated { show(top) } }
            showWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
        }
    }

    private static func show(_ o: Owner) {
        guard let view = o.view, let window = view.window else { return }
        let anchor = window.convertToScreen(view.convert(view.bounds, to: nil))
        panel.show(o.text(), near: anchor, on: window.screen)
    }

    @MainActor
    fileprivate final class Owner: NSObject {
        nonisolated(unsafe) static var key: UInt8 = 0
        weak var view: NSView?
        let text: @MainActor () -> String
        init(view: NSView, text: @escaping @MainActor () -> String) { self.view = view; self.text = text }
        // Explicit selectors: on a plain NSObject, Swift would export these as
        // `mouseEnteredWith:` / `mouseExitedWith:`, and NSTrackingArea's
        // `mouseExited:` would raise "unrecognized selector".
        @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { HoverTip.entered(self) }
        @objc(mouseExited:) func mouseExited(with event: NSEvent) { HoverTip.exited(self) }
    }
}

@MainActor
private final class TipPanel: NSPanel {
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let bg = NSVisualEffectView()
        bg.material = .toolTip
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 6
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: bg.topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -5),
        ])
        contentView = bg
    }

    /// Places the tip just above `anchor` (screen rect), or below if there's no room.
    func show(_ text: String, near anchor: CGRect, on screen: NSScreen?) {
        label.stringValue = text
        let size = contentView!.fittingSize
        let bounds = screen?.visibleFrame ?? .infinite
        var origin = CGPoint(x: anchor.minX, y: anchor.maxY + 6)
        if origin.y + size.height > bounds.maxY { origin.y = anchor.minY - 6 - size.height }
        origin.x = min(max(origin.x, bounds.minX + 4), bounds.maxX - size.width - 4)
        setFrame(CGRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
    }
}
