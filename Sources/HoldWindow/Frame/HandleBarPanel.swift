import AppKit
import HoldWindowCore

/// The 28pt bar along a frame's top edge: drag to move, buttons, resize grip.
@MainActor
final class HandleBarPanel: NSPanel {
    enum Button { case pin, layout, refit, release, close }

    var onButton: ((Button) -> Void)?
    /// Called when the user picks a preset from the layout button's menu.
    var onSnap: ((SnapLayout) -> Void)?
    /// Called when the user picks "Arrange Holders…" from the layout menu.
    var onArrange: (() -> Void)?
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
        pinButton = Self.symbolButton("pin", L("Pin on top"))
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
            (Self.symbolButton("rectangle.split.2x2", L("Move to part of the screen")), .layout),
            (Self.symbolButton("arrow.up.left.and.arrow.down.right", L("Fit window to holder")), .refit),
            (Self.symbolButton("eject", L("Release window")), .release),
            (Self.symbolButton("xmark", L("Close holder")), .close),
        ]
        HoverTip.attach(to: bar) { [weak self] in
            self?.isHosting == true
                ? L("Drag to move the holder and its window · Click to bring the window forward")
                : L("Drag to move the holder · Drag any app's window onto the holder to put it inside")
        }
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        for (b, kind) in buttons {
            let target = ButtonTarget { [weak self, weak b] in
                guard let self else { return }
                if kind == .layout, let b { self.showLayoutMenu(from: b) } else { self.onButton?(kind) }
            }
            b.target = target
            b.action = #selector(ButtonTarget.fire)
            objc_setAssociatedObject(b, &ButtonTarget.key, target, .OBJC_ASSOCIATION_RETAIN)
            HoverTip.attach(to: b) { [weak self] in self?.tip(for: kind) ?? "" }
            stack.addArrangedSubview(b)
        }
        let grip = GripView()
        grip.panel = self
        grip.setAccessibilityLabel(L("Resize holder"))
        HoverTip.attach(to: grip) { L("Drag to resize the holder (the window resizes with it)") }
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
        let label = pinned ? L("Unpin") : L("Pin on top")
        pinButton.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin",
                                  accessibilityDescription: label)
        pinButton.contentTintColor = pinned ? .controlAccentColor : nil
        pinButton.toolTip = label
        pinButton.setAccessibilityLabel(label)
    }

    private func showLayoutMenu(from button: NSButton) {
        let menu = NSMenu()
        let groups: [[SnapLayout]] = [
            [.leftHalf, .rightHalf, .topHalf, .bottomHalf],
            [.topLeft, .topRight, .bottomLeft, .bottomRight],
            [.leftThird, .centerThird, .rightThird, .leftTwoThirds, .rightTwoThirds],
            [.fill],
        ]
        for (i, group) in groups.enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for layout in group {
                let item = NSMenuItem(title: L(layout.title), action: #selector(SnapItem.fire), keyEquivalent: "")
                let target = SnapItem { [weak self] in self?.onSnap?(layout) }
                item.target = target
                item.representedObject = target   // keeps the target alive with the menu
                item.image = NSImage(systemSymbolName: layout.symbol, accessibilityDescription: nil)
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        let arrange = NSMenuItem(title: L("Arrange Holders…"), action: #selector(SnapItem.fire), keyEquivalent: "")
        let arrangeTarget = SnapItem { [weak self] in self?.onArrange?() }
        arrange.target = arrangeTarget
        arrange.representedObject = arrangeTarget
        arrange.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)
        menu.addItem(arrange)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY - 4), in: button)
    }

    /// Hover text: what the button is, then what it does.
    private func tip(for button: Button) -> String {
        switch button {
        case .pin:
            isPinned ? L("Unpin: stop keeping this holder above other windows")
                     : L("Pin on top: keep this holder and its window above other windows")
        case .layout: L("Move to part of the screen: left or right half, a quarter, a third, or fill")
        case .refit: L("Fit window to holder: snap the window back to fill this holder")
        case .release: L("Release window: let it go and leave it where it is")
        case .close: L("Close holder: release the window, then remove this holder")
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

@MainActor
private final class SnapItem: NSObject {
    let action: () -> Void
    init(_ a: @escaping () -> Void) { action = a }
    @objc func fire() { action() }
}

private extension SnapLayout {
    var symbol: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .leftThird: "rectangle.leadingthird.inset.filled"
        case .centerThird: "rectangle.center.inset.filled"
        case .rightThird: "rectangle.trailingthird.inset.filled"
        case .leftTwoThirds: "rectangle.split.3x1.fill"
        case .rightTwoThirds: "rectangle.split.3x1.fill"
        case .fill: "rectangle.fill"
        }
    }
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
