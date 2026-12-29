import Testing
@testable import HoldWindowCore

@Test func enteringFullScreenTriggersExit() {
    var g = FullScreenGate()
    #expect(g.observed(isFullScreen: false) == .none)
    #expect(g.observed(isFullScreen: true) == .exitFullScreen)
    #expect(g.isTransitioning)
}

@Test func exitCompletesWithRefit() {
    var g = FullScreenGate(); _ = g.observed(isFullScreen: true)
    #expect(g.observed(isFullScreen: true) == .none)
    #expect(g.observed(isFullScreen: false) == .refitAfterExit)
    #expect(!g.isTransitioning)
}

@Test func adoptWhileFullScreen() {
    var g = FullScreenGate()
    #expect(g.observed(isFullScreen: true) == .exitFullScreen)
}

// macOS ignores an exit request made during the enter animation, so the gate
// must ask again while the window stays full screen.
@Test func retriesExitWhileStillFullScreen() {
    var g = FullScreenGate(); _ = g.observed(isFullScreen: true)
    #expect(g.observed(isFullScreen: true) == .none)
    #expect(g.observed(isFullScreen: true) == .none)
    #expect(g.observed(isFullScreen: true) == .exitFullScreen)
    #expect(g.isTransitioning)
    #expect(g.observed(isFullScreen: false) == .refitAfterExit)
}
