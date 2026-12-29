import CoreGraphics
import Testing
@testable import HoldWindowCore

private let target = CGRect(x: 100, y: 100, width: 400, height: 300)

@Test func coveredByOverlappingWindowAbove() {
    let above = [CGRect(x: 300, y: 200, width: 400, height: 300)]
    #expect(PinGuard.isCovered(target, byWindowsAbove: above))
}

@Test func notCoveredWhenNothingAboveOverlaps() {
    let above = [CGRect(x: 600, y: 100, width: 200, height: 200)]
    #expect(!PinGuard.isCovered(target, byWindowsAbove: above))
    #expect(!PinGuard.isCovered(target, byWindowsAbove: []))
}

@Test func sliversOfOverlapDoNotCount() {
    // A 2pt sliver along an edge (e.g. touching windows) is not covering.
    let above = [CGRect(x: 498, y: 100, width: 200, height: 300)]
    #expect(!PinGuard.isCovered(target, byWindowsAbove: above))
}

@Test func raisesWhenCovered() {
    var g = PinGuard()
    #expect(g.tick(covered: true, mouseDown: false, now: 0) == .raise)
}

@Test func idleWhenNotCovered() {
    var g = PinGuard()
    #expect(g.tick(covered: false, mouseDown: false, now: 0) == .none)
}

@Test func waitsWhileMouseIsDown() {
    // The user may be dragging or clicking in the covering window; raise after release.
    var g = PinGuard()
    #expect(g.tick(covered: true, mouseDown: true, now: 0) == .none)
    #expect(g.tick(covered: true, mouseDown: false, now: 0.1) == .raise)
}

@Test func throttlesRepeatedRaises() {
    var g = PinGuard()
    _ = g.tick(covered: true, mouseDown: false, now: 0)
    #expect(g.tick(covered: true, mouseDown: false, now: 0.2) == .none)
    #expect(g.tick(covered: true, mouseDown: false, now: PinGuard.minInterval) == .raise)
}

/// Ticks until raising has been given up on; returns the time of the next tick.
private func exhaustRaises(_ g: inout PinGuard) -> Double {
    var t = 0.0
    for _ in 0..<PinGuard.maxAttempts {
        #expect(g.tick(covered: true, mouseDown: false, now: t) == .raise); t += PinGuard.minInterval
    }
    return t
}

@Test func showsMirrorWhenRaisesDoNotUncover() {
    var g = PinGuard()
    let t = exhaustRaises(&g)
    #expect(g.tick(covered: true, mouseDown: false, now: t) == .showMirror)
    #expect(g.isMirroring)
    // Stays quiet while still covered: no more raises, no repeated show.
    #expect(g.tick(covered: true, mouseDown: false, now: t + 1) == .none)
}

@Test func hidesMirrorOnceUncovered() {
    var g = PinGuard()
    let t = exhaustRaises(&g)
    _ = g.tick(covered: true, mouseDown: false, now: t)
    #expect(g.tick(covered: false, mouseDown: false, now: t + 1) == .hideMirror)
    #expect(!g.isMirroring)
    #expect(g.tick(covered: false, mouseDown: false, now: t + 2) == .none)
    // A new cover starts over with a raise.
    #expect(g.tick(covered: true, mouseDown: false, now: t + 3) == .raise)
}

@Test func resetDropsMirrorState() {
    // Unpinning or releasing hides the mirror directly; the guard must not think it's still up.
    var g = PinGuard()
    let t = exhaustRaises(&g)
    _ = g.tick(covered: true, mouseDown: false, now: t)
    g.reset()
    #expect(!g.isMirroring)
    #expect(g.tick(covered: true, mouseDown: false, now: t + 1) == .raise)
}
