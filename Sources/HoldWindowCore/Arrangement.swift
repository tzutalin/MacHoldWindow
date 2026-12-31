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
    /// `minimums` are content sizes a holder's window refused to go below (0 = none); blocks in
    /// the same row (or column) are resized so those windows fit without overlapping a neighbour.
    public static func plan<ID>(order: [ID], count: Int, shape: ArrangeShape, in visible: CGRect,
                                minimums: [ID: CGSize] = [:]) -> ArrangePlan<ID> {
        let content = blocks(order: order, count: count, shape: shape, in: visible, minimums: minimums)
            .map(contentRect(ofBlock:))
        let filled = min(order.count, content.count)
        return ArrangePlan(
            closes: Array(order[filled...]),
            moves: (0..<filled).map { .init(id: order[$0], content: content[$0]) },
            creates: Array(content[filled...]))
    }

    /// The whole-holder blocks `plan` uses: even blocks, resized for `order`'s minimums.
    public static func blocks<ID>(order: [ID], count: Int, shape: ArrangeShape, in visible: CGRect,
                                  minimums: [ID: CGSize]) -> [CGRect] {
        let even = blocks(count: count, shape: shape, in: visible)
        let filled = min(order.count, even.count)
        let blockMinimums = even.indices.map { i -> CGSize in
            guard i < filled, let m = minimums[order[i]] else { return .zero }
            return CGSize(width: m.width, height: m.height > 0 ? m.height + FrameLayout.handleBarHeight : 0)
        }
        return fit(even, minimums: blockMinimums)
    }

    /// The holders in `current` (already in reading order), keeping the user's order for those
    /// still in `order` and adding newcomers after them.
    public static func reconcile<ID: Hashable>(order: [ID], current: [ID]) -> [ID] {
        let live = Set(current), known = Set(order)
        return order.filter(live.contains) + current.filter { !known.contains($0) }
    }

    /// Splits `total` into `minimums.count` lengths that add up to it exactly, each at least its
    /// minimum and the rest as even as possible. Nil when the minimums alone don't fit.
    public static func distribute(_ total: CGFloat, minimums: [CGFloat]) -> [CGFloat]? {
        let mins = minimums.map { $0.rounded(.up) }
        guard !mins.isEmpty, mins.reduce(0, +) <= total else { return nil }
        var fixed = Set<Int>()
        var share = total / CGFloat(mins.count)
        while let i = mins.indices.first(where: { !fixed.contains($0) && mins[$0] > share }) {
            fixed.insert(i)
            let free = mins.count - fixed.count
            guard free > 0 else { break }
            share = (total - fixed.reduce(0) { $0 + mins[$1] }) / CGFloat(free)
        }
        var lengths = mins.indices.map { fixed.contains($0) ? mins[$0] : share.rounded(.down) }
        var rest = total - lengths.reduce(0, +)
        let free = mins.indices.filter { !fixed.contains($0) }
        for i in free where rest >= 1 { lengths[i] += 1; rest -= 1 }
        lengths[free.last ?? lengths.count - 1] += rest
        return lengths
    }

    /// Resizes blocks along rows, then columns, so each is at least its minimum. Rows or
    /// columns that don't need it, or can't fit their minimums, keep their even blocks.
    static func fit(_ blocks: [CGRect], minimums: [CGSize]) -> [CGRect] {
        var result = blocks
        // Rows: blocks sharing a top and bottom edge, left to right.
        for row in Dictionary(grouping: result.indices, by: { [result[$0].minY, result[$0].maxY] }).values
        where row.count > 1 && row.contains(where: { result[$0].width < minimums[$0].width }) {
            let ids = row.sorted { result[$0].minX < result[$1].minX }
            let left = result[ids[0]].minX, right = result[ids[ids.count - 1]].maxX
            guard let widths = distribute(right - left, minimums: ids.map { minimums[$0].width }) else { continue }
            var x = left
            for (i, w) in zip(ids, widths) {
                result[i].origin.x = x
                result[i].size.width = i == ids.last ? right - x : w
                x += w
            }
        }
        // Columns: blocks sharing a left and right edge, top to bottom, with nothing else in their span.
        for column in Dictionary(grouping: result.indices, by: { [result[$0].minX, result[$0].maxX] }).values
        where column.count > 1 && column.contains(where: { result[$0].height < minimums[$0].height }) {
            let span = result[column[0]]
            let crossed = result.indices.contains { i in
                !column.contains(i) && result[i].minX < span.maxX && result[i].maxX > span.minX
            }
            guard !crossed else { continue }
            let ids = column.sorted { result[$0].maxY > result[$1].maxY }
            let top = result[ids[0]].maxY, bottom = result[ids[ids.count - 1]].minY
            guard let heights = distribute(top - bottom, minimums: ids.map { minimums[$0].height }) else { continue }
            var y = top
            for (i, h) in zip(ids, heights) {
                let height = i == ids.last ? y - bottom : h
                result[i].origin.y = y - height
                result[i].size.height = height
                y -= h
            }
        }
        return result
    }
}
