import CoreGraphics
import Foundation

/// An empty frame that can receive a dropped window.
public struct DropTarget: Equatable, Sendable {
    public let id: UUID
    public let body: CGRect
    public init(id: UUID, body: CGRect) { self.id = id; self.body = body }
}

/// Tracks one mouse gesture to tell whether the user is dragging a foreign window,
/// and which drop target (if any) it lands on.
public struct WindowDragTracker {
    private let movedThreshold: CGFloat
    private var startOrigin: CGPoint?
    private var started = false
    public private(set) var isMovingWindow = false

    public init(movedThreshold: CGFloat = 4) { self.movedThreshold = movedThreshold }

    /// Call on every drag event with the dragged window's origin; the first call of a
    /// gesture records the start. `nil` means there is no foreign window to track.
    public mutating func dragged(windowOrigin: CGPoint?) {
        if !started {
            started = true
            startOrigin = windowOrigin
            return
        }
        guard let start = startOrigin, let origin = windowOrigin else { return }
        if abs(origin.x - start.x) > movedThreshold || abs(origin.y - start.y) > movedThreshold {
            isMovingWindow = true
        }
    }

    /// Targets are ordered back-to-front; the frontmost containing target wins.
    public func hoverTarget(cursor: CGPoint, targets: [DropTarget]) -> UUID? {
        guard isMovingWindow else { return nil }
        return targets.last { $0.body.contains(cursor) }?.id
    }

    public mutating func mouseUp(cursor: CGPoint, targets: [DropTarget]) -> UUID? {
        defer { self = WindowDragTracker(movedThreshold: movedThreshold) }
        return hoverTarget(cursor: cursor, targets: targets)
    }

    /// The empty frame a foreign drag ended on when HoldWindow could not read
    /// the dragged window because it lacks Accessibility. The caller shows the
    /// setup guide instead of silently doing nothing.
    public static func needsAccessibility(started: Bool, ownGesture: Bool, hasWindow: Bool,
                                          trusted: Bool, cursor: CGPoint,
                                          targets: [DropTarget]) -> UUID? {
        guard started, !ownGesture, !hasWindow, !trusted else { return nil }
        return targets.last { $0.body.contains(cursor) }?.id
    }
}
