import CoreGraphics
import Testing
@testable import HoldWindowCore

@Test func toAXFlipsY() {
    #expect(Coordinates.toAX(CGRect(x: 100, y: 700, width: 300, height: 200), primaryHeight: 1000)
            == CGRect(x: 100, y: 100, width: 300, height: 200))
}

@Test func roundTrip() {
    let r = CGRect(x: 12, y: 34, width: 56, height: 78)
    #expect(Coordinates.toAppKit(Coordinates.toAX(r, primaryHeight: 900), primaryHeight: 900) == r)
}

@Test func secondaryDisplayAboveAndLeft() {
    #expect(Coordinates.toAX(CGRect(x: -1920, y: 1200, width: 400, height: 300), primaryHeight: 1000)
            == CGRect(x: -1920, y: -500, width: 400, height: 300))
}

@Test func handleBarSitsOnTopOfContent() {
    #expect(FrameLayout.handleBarRect(forContent: CGRect(x: 100, y: 100, width: 400, height: 300))
            == CGRect(x: 100, y: 400, width: 400, height: 28))
}

@Test func contentHangsBelowHandleBar() {
    #expect(FrameLayout.contentRect(handleBarOrigin: CGPoint(x: 50, y: 600),
                                    contentSize: CGSize(width: 400, height: 300))
            == CGRect(x: 50, y: 300, width: 400, height: 300))
}

@Test func anchoredTopKeepsMaxY() {
    #expect(FrameLayout.anchoredTop(CGRect(x: 0, y: 0, width: 400, height: 300),
                                    newSize: CGSize(width: 400, height: 350))
            == CGRect(x: 0, y: -50, width: 400, height: 350))
}
