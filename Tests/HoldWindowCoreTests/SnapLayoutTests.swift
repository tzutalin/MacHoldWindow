import CoreGraphics
import Testing
@testable import HoldWindowCore

// AppKit coordinates: y grows upward, so "top" is the higher y.
private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
private let bar = FrameLayout.handleBarHeight

@Test func leftHalfFillsLeftColumnBelowBar() {
    #expect(SnapLayout.leftHalf.contentRect(in: screen) == CGRect(x: 0, y: 0, width: 500, height: 800 - bar))
}

@Test func rightHalfFillsRightColumn() {
    #expect(SnapLayout.rightHalf.contentRect(in: screen) == CGRect(x: 500, y: 0, width: 500, height: 800 - bar))
}

@Test func topAndBottomHalvesSplitVertically() {
    #expect(SnapLayout.topHalf.contentRect(in: screen) == CGRect(x: 0, y: 400, width: 1000, height: 400 - bar))
    #expect(SnapLayout.bottomHalf.contentRect(in: screen) == CGRect(x: 0, y: 0, width: 1000, height: 400 - bar))
}

@Test func quartersTakeOneCornerEach() {
    #expect(SnapLayout.topLeft.contentRect(in: screen) == CGRect(x: 0, y: 400, width: 500, height: 400 - bar))
    #expect(SnapLayout.topRight.contentRect(in: screen) == CGRect(x: 500, y: 400, width: 500, height: 400 - bar))
    #expect(SnapLayout.bottomLeft.contentRect(in: screen) == CGRect(x: 0, y: 0, width: 500, height: 400 - bar))
    #expect(SnapLayout.bottomRight.contentRect(in: screen) == CGRect(x: 500, y: 0, width: 500, height: 400 - bar))
}

@Test func thirdsUseWholePointsAndCoverTheScreen() {
    let l = SnapLayout.leftThird.contentRect(in: screen)
    let c = SnapLayout.centerThird.contentRect(in: screen)
    let r = SnapLayout.rightThird.contentRect(in: screen)
    #expect(l == CGRect(x: 0, y: 0, width: 333, height: 800 - bar))
    #expect(c == CGRect(x: 333, y: 0, width: 334, height: 800 - bar))
    #expect(r == CGRect(x: 667, y: 0, width: 333, height: 800 - bar))
}

@Test func twoThirdsSpanTwoColumns() {
    #expect(SnapLayout.leftTwoThirds.contentRect(in: screen) == CGRect(x: 0, y: 0, width: 667, height: 800 - bar))
    #expect(SnapLayout.rightTwoThirds.contentRect(in: screen) == CGRect(x: 333, y: 0, width: 667, height: 800 - bar))
}

@Test func fillTakesWholeVisibleArea() {
    #expect(SnapLayout.fill.contentRect(in: screen) == CGRect(x: 0, y: 0, width: 1000, height: 800 - bar))
}

@Test func respectsOffsetScreens() {
    // A second display to the right, with a menu bar / Dock inset visible frame.
    let s = CGRect(x: 1440, y: 70, width: 1920, height: 1010)
    #expect(SnapLayout.topRight.contentRect(in: s) == CGRect(x: 2400, y: 575, width: 960, height: 505 - bar))
}

@Test func everyLayoutHasATitle() {
    for l in SnapLayout.allCases { #expect(!l.title.isEmpty) }
}
