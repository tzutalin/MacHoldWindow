import CoreGraphics
import Testing
@testable import HoldWindowCore

// AppKit coordinates: y grows upward, so the top row has the higher y.
private let land = CGRect(x: 0, y: 0, width: 1200, height: 800)
private let portrait = CGRect(x: 3648, y: -1443, width: 1440, height: 2535)
private let small = CGRect(x: 0, y: 0, width: 600, height: 400)

private func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: w, height: h)
}

/// No overlaps, nothing outside, and the areas add up to the whole: an exact tiling.
private func tiles(_ blocks: [CGRect], _ v: CGRect) -> Bool {
    for (i, a) in blocks.enumerated() {
        guard v.contains(a) else { return false }
        for b in blocks[(i + 1)...] {
            let o = a.intersection(b)
            if !o.isNull, o.width > 0, o.height > 0 { return false }
        }
    }
    let area = blocks.reduce(0) { $0 + $1.width * $1.height }
    return abs(area - v.width * v.height) < 0.001
}

@Test func gridFourIsTwoByTwo() {
    #expect(Arrangement.blocks(count: 4, shape: .grid, in: land)
        == [r(0, 400, 600, 400), r(600, 400, 600, 400), r(0, 0, 600, 400), r(600, 0, 600, 400)])
}

@Test func gridThreeIsBigLeftTwoRight() {
    #expect(Arrangement.blocks(count: 3, shape: .grid, in: land)
        == [r(0, 0, 600, 800), r(600, 400, 600, 400), r(600, 0, 600, 400)])
}

@Test func gridFiveStretchesBottomRow() {
    let b = Arrangement.blocks(count: 5, shape: .grid, in: land)
    #expect(b.count == 5)
    #expect(b[0..<3].allSatisfy { $0.width == 400 && $0.minY == 400 })
    #expect(b[3...].allSatisfy { $0.width == 600 && $0.minY == 0 })
}

@Test func columnsAndRowsSplitEvenly() {
    #expect(Arrangement.blocks(count: 2, shape: .columns, in: land).map(\.width) == [600, 600])
    #expect(Arrangement.blocks(count: 2, shape: .rows, in: land) == [r(0, 400, 1200, 400), r(0, 0, 1200, 400)])
}

@Test func everyCountAndShapeTiles() {
    for n in 1...9 {
        for s in Arrangement.shapes(for: n, in: land) {
            let b = Arrangement.blocks(count: n, shape: s, in: land)
            #expect(b.count == n, "n=\(n) \(s)")
            #expect(tiles(b, land), "n=\(n) \(s)")
        }
    }
}

@Test func blocksTileNegativeOriginDisplay() {
    for n in 1...9 {
        let b = Arrangement.blocks(count: n, shape: Arrangement.defaultShape(count: n, in: portrait), in: portrait)
        #expect(tiles(b, portrait), "n=\(n)")
    }
    let odd = r(0.5, 25.5, 1727, 1091.5)
    let b = Arrangement.blocks(count: 7, shape: .grid, in: odd)
    #expect(tiles(b, odd))
    for block in b {
        for x in [block.minX, block.maxX] where x != odd.minX && x != odd.maxX { #expect(x == x.rounded()) }
        for y in [block.minY, block.maxY] where y != odd.minY && y != odd.maxY { #expect(y == y.rounded()) }
    }
}

@Test func contentRectDropsBar() {
    #expect(Arrangement.contentRect(ofBlock: r(0, 0, 600, 400)) == r(0, 0, 600, 372))
}

@Test func shapeOptions() {
    #expect(Arrangement.shapes(for: 1, in: land) == [.grid])
    #expect(Arrangement.shapes(for: 2, in: land) == [.columns, .rows])
    #expect(Arrangement.shapes(for: 4, in: land) == [.grid, .columns, .rows])
    #expect(Arrangement.shapes(for: 6, in: land) == [.grid])
}

@Test func tooThinShapesAreNotOffered() {
    let s = Arrangement.shapes(for: 4, in: small)
    #expect(!s.contains(.columns))
    #expect(!s.contains(.rows))
    #expect(s.contains(.grid))
}

@Test func defaultShapeIsAlwaysOffered() {
    for v in [land, portrait, small] {
        for n in Arrangement.counts(in: v) {
            #expect(Arrangement.shapes(for: n, in: v).contains(Arrangement.defaultShape(count: n, in: v)), "n=\(n) \(v)")
        }
    }
}

@Test func defaultShapes() {
    #expect(Arrangement.defaultShape(count: 2, in: portrait) == .rows)
    #expect(Arrangement.defaultShape(count: 4, in: portrait) == .grid)
    #expect(Arrangement.defaultShape(count: 3, in: land) == .columns)
    #expect(Arrangement.defaultShape(count: 1, in: land) == .grid)
}

@Test func defaultCountClamps() {
    #expect(Arrangement.defaultCount(holders: 0, in: land) == 2)
    #expect(Arrangement.defaultCount(holders: 3, in: land) == 3)
    #expect(Arrangement.defaultCount(holders: 12, in: land) == 9)
}
