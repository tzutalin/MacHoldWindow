import CoreGraphics
import Foundation
import Testing
@testable import HoldWindowCore

private let id = UUID()
private let t = [DropTarget(id: id, body: CGRect(x: 0, y: 0, width: 400, height: 300))]

@Test func smallJitterIsNotAMove() {
    var k = WindowDragTracker()
    k.dragged(windowOrigin: CGPoint(x: 100, y: 100)); k.dragged(windowOrigin: CGPoint(x: 101, y: 101))
    #expect(!k.isMovingWindow)
    #expect(k.mouseUp(cursor: CGPoint(x: 50, y: 50), targets: t) == nil)
}

@Test func moveAndDropAdopts() {
    var k = WindowDragTracker()
    k.dragged(windowOrigin: CGPoint(x: 100, y: 100)); k.dragged(windowOrigin: CGPoint(x: 150, y: 120))
    #expect(k.hoverTarget(cursor: CGPoint(x: 50, y: 50), targets: t) == id)
    #expect(k.mouseUp(cursor: CGPoint(x: 50, y: 50), targets: t) == id)
    #expect(!k.isMovingWindow)
}

@Test func noForeignWindowNeverMoves() {
    var k = WindowDragTracker()
    k.dragged(windowOrigin: nil); k.dragged(windowOrigin: nil)
    #expect(!k.isMovingWindow)
}

@Test func dropOutsideTargets() {
    var k = WindowDragTracker()
    k.dragged(windowOrigin: .zero); k.dragged(windowOrigin: CGPoint(x: 80, y: 0))
    #expect(k.mouseUp(cursor: CGPoint(x: 900, y: 900), targets: t) == nil)
}

@Test func frontmostTargetWins() {
    var k = WindowDragTracker(); let id2 = UUID()
    let both = t + [DropTarget(id: id2, body: CGRect(x: 100, y: 100, width: 400, height: 300))]
    k.dragged(windowOrigin: .zero); k.dragged(windowOrigin: CGPoint(x: 80, y: 0))
    #expect(k.hoverTarget(cursor: CGPoint(x: 200, y: 200), targets: both) == id2)
}
