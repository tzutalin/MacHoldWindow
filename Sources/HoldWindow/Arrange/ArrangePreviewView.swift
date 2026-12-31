import AppKit
import HoldWindowCore

/// The miniature in the Arrange overview: the display's blocks, labelled with the holder
/// each one gets, and the holders that will close as chips below. Drag one onto another to swap.
@MainActor
final class ArrangePreviewView: NSView {
    /// The display's visible frame (AppKit coordinates).
    var visible: CGRect = .zero { didSet { needsDisplay = true } }
    /// Whole-holder block rects in reading order, in the same coordinates as `visible`.
    var blocks: [CGRect] = [] { didSet { needsDisplay = true } }
    /// Labels in order: blocks first (one per block, "New holder" for spare ones), then will-close.
    var names: [String] = [] { didSet { needsDisplay = true } }
    /// How many entries of `names` are real holders (the rest of the blocks are new).
    var holderCount = 0 { didSet { needsDisplay = true } }
    /// Called with two positions in the order to swap.
    var onSwap: ((Int, Int) -> Void)?

    private static let chipHeight: CGFloat = 22
    private static let chipGap: CGFloat = 6
    private var dragFrom: Int?
    private var dragPoint: CGPoint?

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Height that fits `width` at the display's aspect ratio, plus room for the chips.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        guard visible.width > 0 else { return 200 }
        return min(width * visible.height / visible.width, 320) + Self.chipHeight + Self.chipGap
    }

    // MARK: - Geometry

    private var miniature: CGRect {
        let area = CGRect(x: 0, y: Self.chipHeight + Self.chipGap, width: bounds.width,
                          height: bounds.height - Self.chipHeight - Self.chipGap)
        guard visible.width > 0, visible.height > 0 else { return area }
        let scale = min(area.width / visible.width, area.height / visible.height)
        let size = CGSize(width: visible.width * scale, height: visible.height * scale)
        return CGRect(x: area.midX - size.width / 2, y: area.maxY - size.height, width: size.width, height: size.height)
    }

    private func viewRect(ofBlock b: CGRect) -> CGRect {
        let m = miniature
        let sx = m.width / visible.width, sy = m.height / visible.height
        return CGRect(x: m.minX + (b.minX - visible.minX) * sx, y: m.minY + (b.minY - visible.minY) * sy,
                      width: b.width * sx, height: b.height * sy).insetBy(dx: 1.5, dy: 1.5)
    }

    private var chipRects: [CGRect] {
        let closing = Array(names.dropFirst(blocks.count))
        var x: CGFloat = miniature.minX
        return closing.map { name in
            let w = (name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11)]).width + 20
            defer { x += w + 6 }
            return CGRect(x: x, y: 0, width: w, height: Self.chipHeight)
        }
    }

    /// The order position under `p`: a block index, or `blocks.count + k` for the k-th chip.
    private func index(at p: CGPoint) -> Int? {
        if let i = blocks.indices.first(where: { viewRect(ofBlock: blocks[$0]).contains(p) }) { return i }
        if let k = chipRects.firstIndex(where: { $0.contains(p) }) { return blocks.count + k }
        return nil
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let m = miniature
        NSColor.separatorColor.setFill()
        NSBezierPath(roundedRect: m, xRadius: 6, yRadius: 6).fill()
        for (i, b) in blocks.enumerated() {
            let r = viewRect(ofBlock: b)
            let isNew = i >= holderCount
            let highlighted = dragFrom != nil && dragPoint.map { r.contains($0) } == true
            (highlighted ? NSColor.controlAccentColor.withAlphaComponent(0.35)
                : isNew ? NSColor.controlBackgroundColor.withAlphaComponent(0.6)
                : NSColor.controlAccentColor.withAlphaComponent(0.18)).setFill()
            let path = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
            path.fill()
            NSColor.controlAccentColor.withAlphaComponent(isNew ? 0.3 : 0.8).setStroke()
            if isNew { path.setLineDash([4, 3], count: 2, phase: 0) }
            path.stroke()
            drawLabel(i < names.count ? names[i] : L("New holder"), in: r,
                      color: isNew ? .secondaryLabelColor : .labelColor)
        }
        for (k, r) in chipRects.enumerated() {
            NSColor.quaternaryLabelColor.setFill()
            NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
            drawLabel(names[blocks.count + k], in: r, color: .secondaryLabelColor, size: 11)
        }
    }

    private func drawLabel(_ text: String, in r: CGRect, color: NSColor, size: CGFloat = 12) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .medium),
                                                    .foregroundColor: color, .paragraphStyle: style]
        let h = (text as NSString).size(withAttributes: attrs).height
        (text as NSString).draw(in: CGRect(x: r.minX + 4, y: r.midY - h / 2, width: r.width - 8, height: h),
                                withAttributes: attrs)
    }

    // MARK: - Drag to swap

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        dragFrom = index(at: p).flatMap { $0 < holderCount || $0 >= blocks.count ? $0 : nil }
        dragPoint = p
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragFrom != nil else { return }
        dragPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragFrom = nil; dragPoint = nil; needsDisplay = true }
        guard let from = dragFrom, let to = index(at: convert(event.locationInWindow, from: nil)),
              from != to else { return }
        // Only real holders swap; dropping on a "New holder" block does nothing.
        let isHolder = { (i: Int) in i < self.holderCount || i >= self.blocks.count }
        guard isHolder(to) else { return }
        onSwap?(from, to)
    }
}
