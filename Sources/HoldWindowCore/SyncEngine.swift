import CoreGraphics

/// Decides how a frame's content rect and its hosted window keep each other in sync.
/// Pure state machine: callers feed it observations and carry out the returned command.
public struct SyncEngine {
    public enum Command: Equatable {
        case none
        case setWindow(CGRect)
        case setContent(CGRect)
        case release
    }

    public private(set) var content: CGRect
    /// The smallest size the window has accepted when asked for less (0 = not seen yet).
    public private(set) var minimumSize: CGSize = .zero
    private let tolerance: CGFloat
    /// The window frame we last asked for; observations matching it are our own echo.
    private var expected: CGRect?
    private var userMoving = false

    public init(content: CGRect, tolerance: CGFloat = 2) {
        self.content = content
        self.tolerance = tolerance
    }

    /// The user moved or resized our chrome.
    public mutating func frameChanged(to content: CGRect) -> Command {
        self.content = content
        expected = content
        return .setWindow(content)
    }

    /// The hosted window reported a new frame. `userGesture` is true while the user is
    /// dragging a gesture that began on the hosted window.
    public mutating func windowChanged(to frame: CGRect, userGesture: Bool) -> Command {
        if let expected, approximatelyEqual(frame, expected) { return .none }
        if userGesture {
            if !approximatelyEqual(frame.size, content.size) {
                content = frame
                expected = frame
                return .setContent(frame)
            }
            userMoving = true
            return .none
        }
        expected = content
        return .setWindow(content)
    }

    public mutating func mouseUp(cursor: CGPoint) -> Command {
        guard userMoving else { return .none }
        userMoving = false
        if content.contains(cursor) {
            expected = content
            return .setWindow(content)
        }
        return .release
    }

    /// Call with the read-back frame after every `.setWindow`.
    public mutating func windowAccepted(actual: CGRect) -> Command {
        guard !approximatelyEqual(actual.size, content.size) else { return .none }
        if actual.width > content.width + tolerance {
            minimumSize.width = max(minimumSize.width, actual.width)
        }
        if actual.height > content.height + tolerance {
            minimumSize.height = max(minimumSize.height, actual.height)
        }
        content = FrameLayout.anchoredTop(content, newSize: actual.size)
        expected = content
        return .setContent(content)
    }

    private func approximatelyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && approximatelyEqual(a.size, b.size)
    }

    private func approximatelyEqual(_ a: CGSize, _ b: CGSize) -> Bool {
        abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}
