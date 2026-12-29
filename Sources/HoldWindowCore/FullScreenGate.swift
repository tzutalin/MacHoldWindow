/// Turns a hosted window's native full-screen entry into "exit, then refit to the frame".
public struct FullScreenGate {
    public enum Action: Equatable { case none, exitFullScreen, refitAfterExit }

    public private(set) var isTransitioning = false
    private var lastObserved = false

    public init() {}

    public mutating func observed(isFullScreen: Bool) -> Action {
        defer { lastObserved = isFullScreen }
        if isTransitioning {
            guard !isFullScreen else { return .none }
            isTransitioning = false
            return .refitAfterExit
        }
        if isFullScreen && !lastObserved {
            isTransitioning = true
            return .exitFullScreen
        }
        return .none
    }
}
