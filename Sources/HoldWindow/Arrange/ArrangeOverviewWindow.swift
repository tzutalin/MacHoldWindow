import AppKit
import HoldWindowCore

/// One holder as the overview sees it.
struct ArrangeItem {
    let id: UUID
    let rect: CGRect
    let isEmpty: Bool
    let isPinned: Bool
    let name: String
    /// Smallest content size the window accepts (0 = none seen).
    var minimum: CGSize = .zero
}

/// What the user chose: who fills which block, how many blocks and their shape, on which display.
struct ArrangeRequest {
    let order: [UUID]
    let count: Int
    let shape: ArrangeShape
    let visible: CGRect
}

/// "Arrange Holders": pick a count and shape for one display, preview it, swap, then apply.
@MainActor
final class ArrangeOverviewWindow: NSObject, NSWindowDelegate {
    var onArrange: ((ArrangeRequest) -> Void)?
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
    /// The app that was active before the overview took focus; it gets focus back on close.
    private var previousApp: NSRunningApplication?
    private var screenObserver: NSObjectProtocol?

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 10),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = L("Arrange Holders")
        window.isReleasedWhenClosed = false
        window.level = .modalPanel   // above pinned holders (.floating), so the preview is never covered
        window.delegate = self
        window.contentView = buildContent()
        applyLayoutDirection(window.contentView!)   // the display preview is a map and draws unmirrored
        preview.onSwap = { [weak self] a, b in self?.swap(a, b) }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.screensChanged() } }
    }

    var isVisible: Bool { window.isVisible }

    /// Holders were created or closed while the overview is open: keep the user's order for
    /// the ones still there and add the new ones, so Arrange never moves a holder that's gone.
    func holdersChanged() {
        guard window.isVisible, let screen else { return }
        reload(visible: screen.visibleFrame, items: itemsProvider?(screen) ?? [])
    }

    /// (Re)targets the overview at `screen`, resetting count, shape and swaps, and brings it forward.
    func show(on screen: NSScreen) {
        load(screen: screen, visible: screen.visibleFrame, items: itemsProvider?(screen) ?? [])
        rebuildDisplayPopup()
        center(on: screen.visibleFrame)
        let front = NSWorkspace.shared.frontmostApplication
        if !window.isVisible, front != .current { previousApp = front }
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

    /// Like `load`, but keeps the user's swaps, count and shape where they still apply.
    private func reload(visible: CGRect, items: [ArrangeItem]) {
        self.visible = visible
        self.items = items
        order = Arrangement.reconcile(order: order, current: Arrangement.initialOrder(items.map {
            ArrangeHolder(id: $0.id, rect: $0.rect, isEmpty: $0.isEmpty, isPinned: $0.isPinned)
        }))
        counts = Arrangement.counts(in: visible)
        if !counts.contains(count) { count = counts.last { $0 <= count } ?? counts.first ?? 1 }
        refresh()
        center(on: visible)
    }

    /// A display was added, removed or rearranged: follow ours, or move to the main one if it's gone.
    private func screensChanged() {
        guard window.isVisible else { return }
        guard let old = screen, let current = Self.match(old) else {
            if let main = NSScreen.main ?? NSScreen.screens.first { show(on: main) }
            return
        }
        screen = current
        rebuildDisplayPopup()
        reload(visible: current.visibleFrame, items: itemsProvider?(current) ?? [])
    }

    /// The live NSScreen for the same display as `old` (screens are re-created on changes).
    private static func match(_ old: NSScreen) -> NSScreen? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let id = old.deviceDescription[key] as? NSNumber
        return NSScreen.screens.first { $0.deviceDescription[key] as? NSNumber == id }
    }

    private var minimums: [UUID: CGSize] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.minimum) })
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
        preview.blocks = Arrangement.blocks(order: order, count: count, shape: shape, in: visible,
                                            minimums: minimums)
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
        let request = ArrangeRequest(order: order, count: count, shape: shape, visible: visible)
        window.close()
        onArrange?(request)
    }

    /// Hand focus back to the app the user was in before the overview opened. This undoes our
    /// own activation in `show`, so it's the one other place we call `activate`.
    func windowWillClose(_ notification: Notification) {
        let previous = previousApp
        previousApp = nil
        guard NSApp.isActive, let previous, !previous.isTerminated else { return }
        previous.activate()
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
        buttons.widthAnchor.constraint(equalTo: main.widthAnchor).isActive = true
        // Margins come from the container, not root.edgeInsets: a right-to-left stack
        // applies its insets to the wrong side.
        let container = NSView()
        root.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            root.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
        ])
        return container
    }
}
