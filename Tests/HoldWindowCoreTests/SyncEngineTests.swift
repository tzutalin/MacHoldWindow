import CoreGraphics
import Testing
@testable import HoldWindowCore

private let c = CGRect(x: 0, y: 0, width: 400, height: 300)

@Test func frameChangeCommandsWindow() {
    var e = SyncEngine(content: c)
    let n = c.offsetBy(dx: 10, dy: 10)
    #expect(e.frameChanged(to: n) == .setWindow(n))
}

@Test func echoIgnored() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    #expect(e.windowChanged(to: c.offsetBy(dx: 1, dy: 0), userGesture: false) == .none)
}

@Test func appMovedItselfSnapsBack() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    #expect(e.windowChanged(to: c.offsetBy(dx: 50, dy: 0), userGesture: false) == .setWindow(c))
}

@Test func userResizeFromTopLeftFollows() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    let r = CGRect(x: -20, y: 0, width: 420, height: 330)
    #expect(e.windowChanged(to: r, userGesture: true) == .setContent(r))
    #expect(e.content == r)
}

@Test func userMoveDropOutsideReleases() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    #expect(e.windowChanged(to: c.offsetBy(dx: 600, dy: 0), userGesture: true) == .none)
    #expect(e.mouseUp(cursor: CGPoint(x: 700, y: 150)) == .release)
}

@Test func userMoveDropInsideSnapsBack() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    _ = e.windowChanged(to: c.offsetBy(dx: 30, dy: 0), userGesture: true)
    #expect(e.mouseUp(cursor: CGPoint(x: 200, y: 150)) == .setWindow(c))
}

@Test func mouseUpWithoutMoveIsNoop() {
    var e = SyncEngine(content: c)
    #expect(e.mouseUp(cursor: .zero) == .none)
}

@Test func refusedWidth() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    #expect(e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 500, height: 300))
            == .setContent(CGRect(x: 0, y: 0, width: 500, height: 300)))
}

@Test func refusedHeightKeepsTopEdge() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    #expect(e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 400, height: 350))
            == .setContent(CGRect(x: 0, y: -50, width: 400, height: 350)))
}

@Test func refusedSizeIsLearnedAsMinimum() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    _ = e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 500, height: 300))
    #expect(e.minimumSize == CGSize(width: 500, height: 0))
}

@Test func minimumOnlyGrows() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    _ = e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 500, height: 300))
    _ = e.frameChanged(to: CGRect(x: 0, y: 0, width: 800, height: 600))
    _ = e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 800, height: 600))
    #expect(e.minimumSize == CGSize(width: 500, height: 0))
}

@Test func windowSmallerThanAskedIsNotAMinimum() {
    var e = SyncEngine(content: c); _ = e.frameChanged(to: c)
    _ = e.windowAccepted(actual: CGRect(x: 0, y: 0, width: 300, height: 200))
    #expect(e.minimumSize == .zero)
}
