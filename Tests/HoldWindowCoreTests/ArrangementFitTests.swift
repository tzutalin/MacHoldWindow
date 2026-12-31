import CoreGraphics
import Testing
@testable import HoldWindowCore

private let land = CGRect(x: 0, y: 0, width: 1200, height: 800)
private let bar = FrameLayout.handleBarHeight

@Test func distributeIsEvenWithoutMinimums() {
    #expect(Arrangement.distribute(1200, minimums: [0, 0, 0]) == [400, 400, 400])
}

@Test func distributeGivesAWideWindowItsMinimum() {
    #expect(Arrangement.distribute(1200, minimums: [574, 0, 0]) == [574, 313, 313])
}

@Test func distributeKeepsOtherMinimumsWhenSharing() {
    #expect(Arrangement.distribute(1200, minimums: [574, 350, 0]) == [574, 350, 276])
}

@Test func distributeFailsWhenMinimumsDoNotFit() {
    #expect(Arrangement.distribute(1000, minimums: [600, 600]) == nil)
}

@Test func planWidensAColumnForARefusedWidth() {
    let p = Arrangement.plan(order: [1, 2, 3], count: 3, shape: .columns, in: land,
                             minimums: [1: CGSize(width: 574, height: 0)])
    #expect(p.moves.map(\.content.minX) == [0, 574, 887])
    #expect(p.moves.map(\.content.width) == [574, 313, 313])
    #expect(p.moves.allSatisfy { $0.content.height == 800 - bar })
}

@Test func planWidensANewHolderNeighbourToo() {
    // A refused width shrinks the created holder next to it instead of overlapping it.
    let p = Arrangement.plan(order: [1], count: 2, shape: .columns, in: land,
                             minimums: [1: CGSize(width: 700, height: 0)])
    #expect(p.moves.map(\.content.width) == [700])
    #expect(p.creates == [CGRect(x: 700, y: 0, width: 500, height: 800 - bar)])
}

@Test func planKeepsEvenBlocksWhenMinimumsCannotFit() {
    let even = Arrangement.plan(order: [1, 2], count: 2, shape: .columns, in: land)
    let p = Arrangement.plan(order: [1, 2], count: 2, shape: .columns, in: land,
                             minimums: [1: CGSize(width: 700, height: 0), 2: CGSize(width: 700, height: 0)])
    #expect(p == even)
}

@Test func planAdjustsOnlyTheRowThatNeedsIt() {
    let p = Arrangement.plan(order: [1, 2, 3, 4], count: 4, shape: .grid, in: land,
                             minimums: [2: CGSize(width: 700, height: 0)])
    #expect(p.moves.map(\.content.width) == [500, 700, 600, 600])
    #expect(p.moves.map(\.content.minX) == [0, 500, 0, 600])
}

@Test func planGrowsARowForARefusedHeight() {
    let portrait = CGRect(x: 0, y: 0, width: 800, height: 1200)
    let p = Arrangement.plan(order: [1, 2, 3], count: 3, shape: .rows, in: portrait,
                             minimums: [3: CGSize(width: 0, height: 500)])
    // Block heights 336, 336, 528 (500 content + bar), top to bottom.
    #expect(p.moves.map { $0.content.height + bar } == [336, 336, 528])
    #expect(p.moves.last?.content.minY == 0)
    #expect(p.moves.first.map { $0.content.maxY + bar } == 1200)
}

@Test func reconcileKeepsSurvivorsInPlaceAndAppendsNewcomers() {
    #expect(Arrangement.reconcile(order: [3, 1, 2], current: [4, 2, 1]) == [1, 2, 4])
}
