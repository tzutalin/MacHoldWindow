/// Turns a hosted window's native full-screen entry into "exit, then refit to the frame".
public struct FullScreenGate {
    public enum Action: Equatable { case none, exitFullScreen, refitAfterExit }

    /// macOS ignores an exit request made during the enter animation, so while the
    /// window stays full screen the gate asks again every this many observations.
    public static let retryEvery = 3

    public private(set) var isTransitioning = false
    private var lastObserved = false
    private var stillFullScreen = 0

    public init() {}

    public mutating func observed(isFullScreen: Bool) -> Action {
        defer { lastObserved = isFullScreen }
        if isTransitioning {
            guard !isFullScreen else {
                stillFullScreen += 1
                guard stillFullScreen >= Self.retryEvery else { return .none }
                stillFullScreen = 0
                return .exitFullScreen
            }
            isTransitioning = false
            return .refitAfterExit
        }
        if isFullScreen && !lastObserved {
            isTransitioning = true
            stillFullScreen = 0
            return .exitFullScreen
        }
        return .none
    }
}
