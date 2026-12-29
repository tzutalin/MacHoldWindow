import CoreGraphics

/// Keeps a pinned frame's window visible. Each tick reports whether another app's
/// window covers it. The guard first tries an AX raise (enough when the cover belongs
/// to the same app). macOS ignores raises against another active app, so if the window
/// is still covered after `maxAttempts`, the guard asks for a live mirror on top instead.
/// The mirror stays up until the window is uncovered.
public struct PinGuard {
    public enum Action: Equatable { case none, raise, showMirror, hideMirror }

    public static let minInterval: Double = 0.4
    public static let maxAttempts = 2
    /// Overlap below this many points on either axis (touching edges) isn't covering.
    public static let minOverlap: CGFloat = 4

    private var lastRaise: Double?
    private var attempts = 0
    public private(set) var isMirroring = false

    public init() {}

    public static func isCovered(_ target: CGRect, byWindowsAbove above: [CGRect]) -> Bool {
        above.contains { r in
            let i = r.intersection(target)
            return !i.isNull && i.width >= minOverlap && i.height >= minOverlap
        }
    }

    public mutating func tick(covered: Bool, mouseDown: Bool, now: Double) -> Action {
        guard covered else {
            attempts = 0
            lastRaise = nil
            if isMirroring { isMirroring = false; return .hideMirror }
            return .none
        }
        if isMirroring || mouseDown { return .none }
        if let last = lastRaise, now - last < Self.minInterval - 1e-6 { return .none }
        if attempts >= Self.maxAttempts { isMirroring = true; return .showMirror }
        attempts += 1
        lastRaise = now
        return .raise
    }

    /// Forgets all state, e.g. after the app layer tore the mirror down itself.
    public mutating func reset() { self = PinGuard() }
}
