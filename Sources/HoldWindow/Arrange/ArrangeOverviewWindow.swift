import AppKit
import HoldWindowCore

/// One holder as the overview sees it.
struct ArrangeItem {
    let id: UUID
    let rect: CGRect
    let isEmpty: Bool
    let isPinned: Bool
    let name: String
}

/// "Arrange Holders": pick a count and shape for one display, preview it, swap, then apply.
@MainActor
final class ArrangeOverviewWindow: NSObject, NSWindowDelegate {
    var onArrange: ((ArrangePlan<UUID>) -> Void)?
    /// The holders that take part on a screen.
    var itemsProvider: ((NSScreen) -> [ArrangeItem])?

    private let window: NSWindow
    private let preview = ArrangePreviewView()
    private let displayPopup = NSPopUpButton()
    private let displayRow = NSStackView()
    private let countLabel = NSTextField(labelWithString: "")
    private let stepper = NSStepper()
    private let shapeControl = NSSegmentedControl()
    private let shapeRow = NSStackView()
    private let closingLabel = NSTextField(wrappingLabelWithString: "")
    private var previewHeight: NSLayoutConstraint!

    private var screen: NSScreen?
    private var visible: CGRect = .zero
    private var items: [ArrangeItem] = []
    private var order: [UUID] = []
    private var counts: [Int] = [1]
    private var count = 1
    private var shapes: [ArrangeShape] = [.grid]
    private var shape: ArrangeShape = .grid

    private static let previewWidth: CGFloat = 360

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 10),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = L("Arrange Holders")
        window.isReleasedWhenClosed = false
        window.level = .modalPanel   // above pinned holders (.floating), so the preview is never covered
        window.delegate = self
        window.contentView = buildContent()
        preview.onSwap = { [weak self] a, b in self?.swap(a, b) }
    }

    /// (Re)targets the overview at `screen`, resetting count, shape and swaps, and brings it forward.
    func show(on screen: NSScreen) {
        load(screen: screen, visible: screen.visibleFrame, items: itemsProvider?(screen) ?? [])
        rebuildDisplayPopup()
        center(on: screen.visibleFrame)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate()   // our own app, so Return and Esc reach the window
    }

    #if DEBUG
    /// Test hook (`--render-arrange <dir>`): writes arrange.png for a fake landscape display.
    func render(to url: URL) {
        let fake: [ArrangeItem] = [
            .init(id: UUID(), rect: CGRect(x: 0, y: 500, width: 600, height: 400), isEmpty: false, isPinned: false, name: "Safari"),
            .init(id: UUID(), rect: CGRect(x: 700, y: 500, width: 600, height: 400), isEmpty: false, isPinned: true, name: "TextEdit"),
            .init(id: UUID(), rect: CGRect(x: 0, y: 0, width: 600, height: 400), isEmpty: true, isPinned: false, name: L("Empty holder")),
        ]
        load(screen: nil, visible: CGRect(x: 0, y: 0, width: 1440, height: 875), items: fake)
        displayRow.isHidden = true
        // cacheDisplay draws no window background; pin light so label text shows on the PNG.
        window.appearance = NSAppearance(named: .aqua)
        center(on: CGRect(x: -10000, y: -10000, width: 0, height: 0))
        window.orderFrontRegardless()
        window.displayIfNeeded()
        guard let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        window.orderOut(nil)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif

    // MARK: - State

    private func load(screen: NSScreen?, visible: CGRect, items: [ArrangeItem]) {
        self.screen = screen
        self.visible = visible
        self.items = items
        order = Arrangement.initialOrder(items.map {
            ArrangeHolder(id: $0.id, rect: $0.rect, isEmpty: $0.isEmpty, isPinned: $0.isPinned)
        })
        counts = Arrangement.counts(in: visible)
        count = Arrangement.defaultCount(holders: items.count, in: visible)
        shape = Arrangement.defaultShape(count: count, in: visible)
        refresh()
    }

    private var plan: ArrangePlan<UUID> {
        Arrangement.plan(order: order, count: count, shape: shape, in: visible)
    }

    private func refresh() {
        shapes = Arrangement.shapes(for: count, in: visible)
        if !shapes.contains(shape) { shape = Arrangement.defaultShape(count: count, in: visible) }

        countLabel.stringValue = count == 1 ? L("1 holder") : L("%lld holders", count)
        stepper.minValue = Double(counts.first ?? 1)
        stepper.maxValue = Double(counts.last ?? 1)
        stepper.integerValue = count

        shapeControl.segmentCount = shapes.count
        for (i, s) in shapes.enumerated() {
            shapeControl.setLabel(L(s.title), forSegment: i)
            shapeControl.setWidth(0, forSegment: i)
        }
        shapeControl.selectedSegment = shapes.firstIndex(of: shape) ?? 0
        shapeRow.isHidden = shapes.count <= 1

        let names = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.name) })
        let closing = Array(order.dropFirst(count))
        closingLabel.stringValue = closing.isEmpty ? "" :
            L("Will close: %@. Their windows stay where they are.",
              ListFormatter.localizedString(byJoining: closing.compactMap { names[$0] }))
        closingLabel.isHidden = closing.isEmpty

        preview.visible = visible
        preview.blocks = Arrangement.blocks(count: count, shape: shape, in: visible)
        preview.holderCount = min(order.count, count)
        preview.names = order.prefix(count).compactMap { names[$0] }
            + Array(repeating: L("New holder"), count: max(0, count - order.count))
            + closing.compactMap { names[$0] }
        previewHeight.constant = preview.preferredHeight(forWidth: Self.previewWidth)
    }

    private func swap(_ a: Int, _ b: Int) {
        guard a < order.count, b < order.count else { return }
        order.swapAt(a, b)
        refresh()
    }

    // MARK: - Actions

    @objc private func countChanged() {
        let wanted = stepper.integerValue
        // Step to the nearest allowed count in the direction the user pressed.
        let next = wanted > count ? counts.first { $0 >= wanted } : counts.last { $0 <= wanted }
        count = next ?? count
        refresh()
    }

    @objc private func shapeChanged() {
        let i = shapeControl.selectedSegment
        guard shapes.indices.contains(i) else { return }
        shape = shapes[i]
        refresh()
    }

    @objc private func displayChanged() {
        let i = displayPopup.indexOfSelectedItem
        guard NSScreen.screens.indices.contains(i) else { return }
        show(on: NSScreen.screens[i])
    }

    @objc private func arrange() {
        let p = plan
        window.close()
        onArrange?(p)
    }

    @objc private func cancel() { window.close() }

    // MARK: - Layout

    private func rebuildDisplayPopup() {
        displayPopup.removeAllItems()
        displayPopup.addItems(withTitles: NSScreen.screens.map(\.localizedName))
        if let screen, let i = NSScreen.screens.firstIndex(of: screen) { displayPopup.selectItem(at: i) }
        displayRow.isHidden = NSScreen.screens.count <= 1
    }

    private func center(on visible: CGRect) {
        if let content = window.contentView { window.setContentSize(content.fittingSize) }
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
    }

    private func buildContent() -> NSView {
        displayPopup.target = self
        displayPopup.action = #selector(displayChanged)
        displayRow.orientation = .horizontal
        displayRow.addArrangedSubview(NSTextField(labelWithString: L("Display")))
        displayRow.addArrangedSubview(displayPopup)

        stepper.target = self
        stepper.action = #selector(countChanged)
        stepper.increment = 1
        stepper.valueWraps = false
        let countRow = NSStackView(views: [NSTextField(labelWithString: L("Holders")), countLabel, stepper])
        countRow.orientation = .horizontal

        shapeControl.target = self
        shapeControl.action = #selector(shapeChanged)
        shapeControl.trackingMode = .selectOne
        shapeRow.orientation = .horizontal
        shapeRow.addArrangedSubview(NSTextField(labelWithString: L("Shape")))
        shapeRow.addArrangedSubview(shapeControl)

        let hint = NSTextField(wrappingLabelWithString: L("Drag a block onto another to swap."))
        hint.textColor = .secondaryLabelColor
        closingLabel.textColor = .secondaryLabelColor
        for label in [hint, closingLabel] { label.preferredMaxLayoutWidth = 250 }

        let controls = NSStackView(views: [displayRow, countRow, shapeRow, hint, closingLabel])
        controls.orientation = .vertical
        controls.alignment = .leading
        controls.spacing = 12
        controls.widthAnchor.constraint(equalToConstant: 250).isActive = true

        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.widthAnchor.constraint(equalToConstant: Self.previewWidth).isActive = true
        previewHeight = preview.heightAnchor.constraint(equalToConstant: 220)
        previewHeight.isActive = true

        let main = NSStackView(views: [preview, controls])
        main.orientation = .horizontal
        main.alignment = .top
        main.spacing = 20

        let cancelButton = NSButton(title: L("Cancel"), target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1b}"
        let arrangeButton = NSButton(title: L("Arrange"), target: self, action: #selector(arrange))
        arrangeButton.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSView(), cancelButton, arrangeButton])
        buttons.orientation = .horizontal

        let root = NSStackView(views: [main, buttons])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 16
        root.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        buttons.widthAnchor.constraint(equalTo: main.widthAnchor).isActive = true
        return root
    }
}
