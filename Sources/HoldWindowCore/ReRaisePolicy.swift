/// Decides whether a pinned frame's hosted window should be put back on top after
/// another app activates. Raises at most once per activation.
public struct ReRaisePolicy {
    public enum Decision: Equatable { case raise, skip, deferUntilMouseUp }

    public struct Context {
        public var isPinned: Bool
        public var hostedPID: Int32
        public var activatedPID: Int32
        public var ownPID: Int32
        public var mouseDown: Bool
        public var windowOnScreen: Bool
        public var activationID: Int

        public init(isPinned: Bool, hostedPID: Int32, activatedPID: Int32, ownPID: Int32,
                    mouseDown: Bool, windowOnScreen: Bool, activationID: Int) {
            self.isPinned = isPinned
            self.hostedPID = hostedPID
            self.activatedPID = activatedPID
            self.ownPID = ownPID
            self.mouseDown = mouseDown
            self.windowOnScreen = windowOnScreen
            self.activationID = activationID
        }
    }

    private var lastRaisedActivation: Int?

    public init() {}

    public mutating func decide(_ c: Context) -> Decision {
        if !c.isPinned || c.activatedPID == c.hostedPID || c.activatedPID == c.ownPID
            || !c.windowOnScreen || lastRaisedActivation == c.activationID {
            return .skip
        }
        if c.mouseDown { return .deferUntilMouseUp }
        lastRaisedActivation = c.activationID
        return .raise
    }
}
