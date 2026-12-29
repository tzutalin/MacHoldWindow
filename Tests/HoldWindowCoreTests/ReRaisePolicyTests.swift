import Testing
@testable import HoldWindowCore

private func ctx(_ f: (inout ReRaisePolicy.Context) -> Void = { _ in }) -> ReRaisePolicy.Context {
    var c = ReRaisePolicy.Context(isPinned: true, hostedPID: 10, activatedPID: 20, ownPID: 1,
                                  mouseDown: false, windowOnScreen: true, activationID: 1)
    f(&c)
    return c
}

@Test func raisesWhenPinnedAndOtherAppActivates() {
    var p = ReRaisePolicy(); #expect(p.decide(ctx()) == .raise)
}

@Test func oncePerActivation() {
    var p = ReRaisePolicy(); _ = p.decide(ctx()); #expect(p.decide(ctx()) == .skip)
}

@Test func skipsWhenUnpinned() {
    var p = ReRaisePolicy(); #expect(p.decide(ctx { $0.isPinned = false }) == .skip)
}

@Test func skipsForHostedOrOwnApp() {
    var p = ReRaisePolicy()
    #expect(p.decide(ctx { $0.activatedPID = 10 }) == .skip)
    #expect(p.decide(ctx { $0.activatedPID = 1 }) == .skip)
}

@Test func defersWhileMouseDown() {
    var p = ReRaisePolicy()
    #expect(p.decide(ctx { $0.mouseDown = true }) == .deferUntilMouseUp)
    #expect(p.decide(ctx()) == .raise)
}

@Test func skipsWhenWindowNotOnScreen() {
    var p = ReRaisePolicy(); #expect(p.decide(ctx { $0.windowOnScreen = false }) == .skip)
}
