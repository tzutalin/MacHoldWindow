import CoreGraphics
import Testing
@testable import HoldWindowCore

private let land = CGRect(x: 0, y: 0, width: 1200, height: 800)

private func h(_ id: Int, _ x: CGFloat, _ y: CGFloat, empty: Bool = false, pinned: Bool = false) -> ArrangeHolder<Int> {
    ArrangeHolder(id: id, rect: CGRect(x: x, y: y, width: 300, height: 200), isEmpty: empty, isPinned: pinned)
}

@Test func readingOrderTopRowFirst() {
    #expect(Arrangement.initialOrder([h(1, 0, 0), h(2, 700, 500)]) == [2, 1])
}

@Test func nearlyLevelHoldersAreOneRow() {
    #expect(Arrangement.initialOrder([h(1, 600, 500), h(2, 0, 488)]) == [2, 1])
}

@Test func orderGroupsUnpinnedPinnedEmpty() {
    let order = Arrangement.initialOrder([
        h(1, 0, 500, empty: true), h(2, 700, 500, pinned: true), h(3, 0, 0),
    ])
    #expect(order == [3, 2, 1])
}

@Test func planMovesInBlockOrder() {
    let b = Arrangement.blocks(count: 2, shape: .columns, in: land)
    let p = Arrangement.plan(order: [1, 2], count: 2, shape: .columns, in: land)
    #expect(p.moves == [.init(id: 1, content: Arrangement.contentRect(ofBlock: b[0])),
                        .init(id: 2, content: Arrangement.contentRect(ofBlock: b[1]))])
    #expect(p.creates.isEmpty)
    #expect(p.closes.isEmpty)
}

@Test func missingBlocksBecomeCreates() {
    let b = Arrangement.blocks(count: 4, shape: .grid, in: land)
    let p = Arrangement.plan(order: [1], count: 4, shape: .grid, in: land)
    #expect(p.moves == [.init(id: 1, content: Arrangement.contentRect(ofBlock: b[0]))])
    #expect(p.creates == b[1...].map(Arrangement.contentRect(ofBlock:)))
}

@Test func extrasBeyondCountClose() {
    #expect(Arrangement.plan(order: [1, 2, 3], count: 2, shape: .columns, in: land).closes == [3])
    #expect(Arrangement.plan(order: Array(1...12), count: 9, shape: .grid, in: land).closes == [10, 11, 12])
}

@Test func planPartitionsEveryHolderOnce() {
    for holders in 0...12 {
        for count in 1...9 {
            let order = Array(0..<holders)
            let p = Arrangement.plan(order: order, count: count, shape: .grid, in: land)
            let seen = p.moves.map(\.id) + p.closes
            #expect(seen.sorted() == order, "holders=\(holders) count=\(count)")
            #expect(p.moves.count + p.creates.count == count, "holders=\(holders) count=\(count)")
        }
    }
}

@Test func swapIntoWillCloseChangesWhoCloses() {
    var order = [1, 2, 3]
    order.swapAt(0, 2)
    let p = Arrangement.plan(order: order, count: 2, shape: .columns, in: land)
    #expect(p.closes == [1])
    #expect(p.moves.first?.id == 3)
}
