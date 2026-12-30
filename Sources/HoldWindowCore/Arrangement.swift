import CoreGraphics

/// How "Arrange Holders" splits a display into blocks.
public enum ArrangeShape: CaseIterable, Sendable {
    case grid, columns, rows

    public var title: String {
        switch self {
        case .grid: "Grid"
        case .columns: "Columns"
        case .rows: "Rows"
        }
    }
}

/// Even tilings of a display's visible frame (AppKit coordinates) into 1…9 holder blocks.
/// A block is a whole holder: its top `FrameLayout.handleBarHeight` is the bar.
public enum Arrangement {
    public static let maxCount = 9
    /// Smallest usable holder content (matches the body panel's minimum size).
    public static let minContent = CGSize(width: 160, height: 120)

    /// Whole-holder rects in reading order (top row first, left to right) that tile `visible` exactly.
    public static func blocks(count n: Int, shape: ArrangeShape, in visible: CGRect) -> [CGRect] {
        guard n > 0 else { return [] }
        if shape == .grid, n == 3 {
            let x = edge(visible.minX, visible.width, 1, 2)
            let y = edge(visible.maxY, -visible.height, 1, 2)
            return [
                CGRect(x: visible.minX, y: visible.minY, width: x - visible.minX, height: visible.height),
                CGRect(x: x, y: y, width: visible.maxX - x, height: visible.maxY - y),
                CGRect(x: x, y: visible.minY, width: visible.maxX - x, height: y - visible.minY),
            ]
        }
        let rowCounts: [Int]
        switch shape {
        case .columns: rowCounts = [n]
        case .rows: rowCounts = Array(repeating: 1, count: n)
        case .grid:
            let cols = Int(Double(n).squareRoot().rounded(.up))
            let rows = (n + cols - 1) / cols
            rowCounts = Array(repeating: cols, count: rows - 1) + [n - cols * (rows - 1)]
        }
        var result: [CGRect] = []
        for (j, k) in rowCounts.enumerated() {
            let top = edge(visible.maxY, -visible.height, j, rowCounts.count)
            let bottom = edge(visible.maxY, -visible.height, j + 1, rowCounts.count)
            for i in 0..<k {
                let left = edge(visible.minX, visible.width, i, k)
                let right = edge(visible.minX, visible.width, i + 1, k)
                result.append(CGRect(x: left, y: bottom, width: right - left, height: top - bottom))
            }
        }
        return result
    }

    /// The holder content inside a block: the block minus the bar along its top.
    public static func contentRect(ofBlock block: CGRect) -> CGRect {
        CGRect(x: block.minX, y: block.minY, width: block.width,
               height: max(0, block.height - FrameLayout.handleBarHeight))
    }

    /// Shapes worth offering for `count`, keeping only those whose blocks all fit `minContent`.
    public static func shapes(for count: Int, in visible: CGRect) -> [ArrangeShape] {
        let candidates: [ArrangeShape] = switch count {
        case ..<1: []
        case 1: [.grid]
        case 2: [.columns, .rows]
        case 3...4: [.grid, .columns, .rows]
        default: [.grid]
        }
        return candidates.filter { fits(blocks(count: count, shape: $0, in: visible)) }
    }

    /// Rows on portrait and columns on landscape for up to 3, a grid above that.
    public static func defaultShape(count: Int, in visible: CGRect) -> ArrangeShape {
        let preferred: ArrangeShape =
            count <= 1 || count > 3 ? .grid : (visible.height > visible.width ? .rows : .columns)
        let offered = shapes(for: count, in: visible)
        return offered.contains(preferred) ? preferred : (offered.first ?? .grid)
    }

    /// The counts (1…9) that have at least one shape that fits.
    public static func counts(in visible: CGRect) -> [Int] {
        (1...maxCount).filter { !shapes(for: $0, in: visible).isEmpty }
    }

    /// Start at the number of holders already there (2 when there are none), within what fits.
    public static func defaultCount(holders: Int, in visible: CGRect) -> Int {
        let target = holders == 0 ? 2 : min(holders, maxCount)
        let allowed = counts(in: visible)
        return allowed.last { $0 <= target } ?? allowed.first ?? 1
    }

    // MARK: - Private

    /// The i-th of k even divisions from `origin` along `length` (negative to go down).
    /// Outer edges stay exact; inner ones are rounded so neighbours share them.
    private static func edge(_ origin: CGFloat, _ length: CGFloat, _ i: Int, _ k: Int) -> CGFloat {
        if i == 0 { return origin }
        if i == k { return origin + length }
        return (origin + length * CGFloat(i) / CGFloat(k)).rounded()
    }

    private static func fits(_ blocks: [CGRect]) -> Bool {
        blocks.allSatisfy {
            $0.width >= minContent.width && contentRect(ofBlock: $0).height >= minContent.height
        }
    }
}

/// A holder on the display being arranged. `rect` is the whole holder (content plus bar).
public struct ArrangeHolder<ID: Hashable & Sendable>: Sendable {
    public var id: ID
    public var rect: CGRect
    public var isEmpty: Bool
    public var isPinned: Bool

    public init(id: ID, rect: CGRect, isEmpty: Bool, isPinned: Bool) {
        self.id = id
        self.rect = rect
        self.isEmpty = isEmpty
        self.isPinned = isPinned
    }
}

/// What Arrange does: close these, move those to new content rects, create empty holders here.
public struct ArrangePlan<ID: Hashable & Sendable>: Sendable, Equatable {
    public struct Move: Sendable, Equatable {
        public var id: ID
        public var content: CGRect
        public init(id: ID, content: CGRect) {
            self.id = id
            self.content = content
        }
    }

    public var closes: [ID]
    public var moves: [Move]
    public var creates: [CGRect]
}

extension Arrangement {
    /// Holders whose tops are within this many points read as one row.
    public static let rowTolerance: CGFloat = 40

    /// Reading order (top row first, left to right), then hosted unpinned, hosted pinned, empty.
    /// The order decides who fills which block and, past the count, who closes.
    public static func initialOrder<ID>(_ holders: [ArrangeHolder<ID>]) -> [ID] {
        var rows: [[ArrangeHolder<ID>]] = []
        for holder in holders.sorted(by: { $0.rect.maxY > $1.rect.maxY }) {
            if let top = rows.last?.first?.rect.maxY, top - holder.rect.maxY <= rowTolerance {
                rows[rows.count - 1].append(holder)
            } else {
                rows.append([holder])
            }
        }
        let reading = rows.flatMap { $0.sorted { $0.rect.minX < $1.rect.minX } }
        func group(_ h: ArrangeHolder<ID>) -> Int { h.isEmpty ? 2 : (h.isPinned ? 1 : 0) }
        return (0...2).flatMap { g in reading.filter { group($0) == g }.map(\.id) }
    }

    /// `order[0..<count]` fill the blocks in reading order; the rest close; spare blocks get new holders.
    public static func plan<ID>(order: [ID], count: Int, shape: ArrangeShape, in visible: CGRect) -> ArrangePlan<ID> {
        let content = blocks(count: count, shape: shape, in: visible).map(contentRect(ofBlock:))
        let filled = min(order.count, content.count)
        return ArrangePlan(
            closes: Array(order[filled...]),
            moves: (0..<filled).map { .init(id: order[$0], content: content[$0]) },
            creates: Array(content[filled...]))
    }
}
