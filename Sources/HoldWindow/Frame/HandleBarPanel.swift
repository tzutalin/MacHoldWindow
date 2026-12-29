import AppKit
import HoldWindowCore

/// The 28pt bar along a frame's top edge: drag to move, buttons, resize grip.
@MainActor
final class HandleBarPanel: NSPanel {
    enum Button { case pin, refit, release, close }

    var onButton: ((Button) -> Void)?
    /// Called with the new bar origin while the user drags the bar.
    var onDrag: ((CGPoint) -> Void)?
    /// Called on a click (mouse down + up without moving) on the bar background.
    var onBackgroundClick: (() -> Void)?
    /// Called with (dx, dy) in screen points while the grip is dragged.
    var onGripDrag: ((CGFloat, CGFloat) -> Void)?

    private let pinButton: NSButton
    private var isPinned = false
    /// Whether a window is hosted; changes what the bar's hover label says.
    var isHosting = false

    init() {
        pinButton = Self.symbolButton("pin", "Pin on top")
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false

        let bar = BarView()
        bar.panel = self
        let effect = NSVisualEffectView()
        effect.material = .titlebar
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 6
        effect.layer?.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        effect.autoresizingMask = [.width, .height]
        bar.addSubview(effect)

        let buttons: [(NSButton, Button)] = [
            (pinButton, .pin),
            (Self.symbolButton("arrow.up.left.and.arrow.down.right", "Fit window to frame"), .refit),
            (Self.symbolButton("eject", "Release window"), .release),
            (Self.symbolButton("xmark", "Close frame"), .close),
        ]
        HoverTip.attach(to: bar) { [weak self] in
            self?.isHosting == true
                ? "Drag to move the frame and its window · Click to bring the window forward"
                : "Drag to move the frame · Drag any app's window onto the frame to put it inside"
        }
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        for (b, kind) in buttons {
            let target = ButtonTarget { [weak self] in self?.onButton?(kind) }
            b.target = target
            b.action = #selector(ButtonTarget.fire)
            objc_setAssociatedObject(b, &ButtonTarget.key, target, .OBJC_ASSOCIATION_RETAIN)
            HoverTip.attach(to: b) { [weak self] in self?.tip(for: kind) ?? "" }
            stack.addArrangedSubview(b)
        }
        let grip = GripView()
        grip.panel = self
        grip.setAccessibilityLabel("Resize frame")
        HoverTip.attach(to: grip) { "Drag to resize the frame (the window resizes with it)" }
        for v in [stack, grip] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
            stack.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            grip.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            grip.topAnchor.constraint(equalTo: bar.topAnchor),
            grip.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            grip.widthAnchor.constraint(equalToConstant: FrameLayout.handleBarHeight),
        ])
        contentView = bar
    }

    func setPinned(_ pinned: Bool) {
        isPinned = pinned
        let label = pinned ? "Unpin" : "Pin on top"
        pinButton.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin",
                                  accessibilityDescription: label)
        pinButton.contentTintColor = pinned ? .controlAccentColor : nil
        pinButton.toolTip = label
        pinButton.setAccessibilityLabel(label)
    }

    /// Hover text: what the button is, then what it does.
    private func tip(for button: Button) -> String {
        switch button {
        case .pin:
            isPinned ? "Unpin: stop keeping this frame above other windows"
                     : "Pin on top: keep this frame and its window above other windows"
        case .refit: "Fit window to frame: snap the window back to fill this frame"
        case .release: "Release window: let it go and leave it where it is"
        case .close: "Close frame: release the window, then remove this frame"
        }
    }

    private static func symbolButton(_ symbol: String, _ label: String) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: label)!,
                         target: nil, action: nil)
        b.isBordered = false
        b.toolTip = label
        b.setAccessibilityLabel(label)
        return b
    }
}

@MainActor
private final class ButtonTarget: NSObject {
    nonisolated(unsafe) static var key: UInt8 = 0
    let action: () -> Void
    init(_ a: @escaping () -> Void) { action = a }
    @objc func fire() { HoverTip.dismiss(); action() }
}

/// Bar background: manual dragging (so we see every move) and click detection.
private final class BarView: NSView {
    weak var panel: HandleBarPanel?
    private var start: NSPoint?
    private var startOrigin: NSPoint = .zero
    private var moved = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        HoverTip.dismiss()
        start = NSEvent.mouseLocation
        startOrigin = window?.frame.origin ?? .zero
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, let panel else { return }
        let p = NSEvent.mouseLocation
        let dx = p.x - start.x, dy = p.y - start.y
        if abs(dx) + abs(dy) > 2 { moved = true }
        guard moved else { return }
        panel.onDrag?(CGPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if !moved { panel?.onBackgroundClick?() }
        start = nil
    }
}

/// Resize grip at the right end of the bar.
private final class GripView: NSView {
    weak var panel: HandleBarPanel?
    private var last: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.tertiaryLabelColor.setStroke()
        for i in 0..<3 {
            let o = CGFloat(i) * 4
            let p = NSBezierPath()
            p.move(to: NSPoint(x: bounds.maxX - 6 - o, y: 6))
            p.line(to: NSPoint(x: bounds.maxX - 6, y: 6 + o))
            p.lineWidth = 1
            p.stroke()
        }
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func mouseDown(with event: NSEvent) { HoverTip.dismiss(); last = NSEvent.mouseLocation }
    override func mouseDragged(with event: NSEvent) {
        guard let l = last else { return }
        let p = NSEvent.mouseLocation
        panel?.onGripDrag?(p.x - l.x, p.y - l.y)
        last = p
    }
    override func mouseUp(with event: NSEvent) { last = nil }
}
