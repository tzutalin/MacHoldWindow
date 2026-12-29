import AppKit
import ApplicationServices
import HoldWindowCore

enum AXWindowError: Error, Equatable {
    case apiDisabled, notSettable, cannotComplete, invalidElement, other(Int32)

    init(_ e: AXError) {
        switch e {
        case .apiDisabled: self = .apiDisabled
        case .attributeUnsupported, .actionUnsupported: self = .notSettable
        case .cannotComplete: self = .cannotComplete
        case .invalidUIElement: self = .invalidElement
        default: self = .other(e.rawValue)
        }
    }
}

/// A window of another app, addressed through the Accessibility API.
/// All rects are AppKit global coordinates; AX conversion happens only here.
/// Immutable handle (element + pid); AXUIElement is a thread-safe CF type.
final class AXWindow: @unchecked Sendable {
    let element: AXUIElement
    let pid: pid_t

    init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.pid = pid
    }

    private static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    var frame: CGRect? {
        guard let pos: CGPoint = value(kAXPositionAttribute, .cgPoint),
              let size: CGSize = value(kAXSizeAttribute, .cgSize) else { return nil }
        return Coordinates.toAppKit(CGRect(origin: pos, size: size), primaryHeight: Self.primaryHeight)
    }

    /// Size, then position, then size again, so moves across displays with
    /// different scaling (or clamped by screen bounds) land correctly.
    func setFrame(_ r: CGRect) throws(AXWindowError) {
        let ax = Coordinates.toAX(r, primaryHeight: Self.primaryHeight)
        // A refused size is tolerated: callers read the frame back and adapt to it.
        // Only a refused position means the window can't be steered at all.
        try? set(kAXSizeAttribute, ax.size, .cgSize)
        try set(kAXPositionAttribute, ax.origin, .cgPoint)
        try? set(kAXSizeAttribute, ax.size, .cgSize)
    }

    var isFullScreen: Bool { bool("AXFullScreen") }

    func setFullScreen(_ on: Bool) throws(AXWindowError) {
        try setBool("AXFullScreen", on)
    }

    var isMinimized: Bool { bool(kAXMinimizedAttribute) }

    func setMinimized(_ on: Bool) throws(AXWindowError) {
        try setBool(kAXMinimizedAttribute, on)
    }

    func raise() throws(AXWindowError) {
        let e = AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        if e != .success { throw AXWindowError(e) }
    }

    var title: String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &v) == .success else { return nil }
        return v as? String
    }

    func isSameWindow(as o: AXWindow) -> Bool { CFEqual(element, o.element) }

    // MARK: - Attribute helpers

    private func value<T: BitwiseCopyable>(_ attr: String, _ type: AXValueType) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        let p = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { p.deallocate() }
        return AXValueGetValue(v as! AXValue, type, p) ? p.pointee : nil
    }

    private func set<T: BitwiseCopyable>(_ attr: String, _ value: T, _ type: AXValueType) throws(AXWindowError) {
        var value = value
        guard let ax = AXValueCreate(type, &value) else { throw .other(-1) }
        let e = AXUIElementSetAttributeValue(element, attr as CFString, ax)
        if e != .success { throw AXWindowError(e) }
    }

    private func bool(_ attr: String) -> Bool {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr as CFString, &v) == .success else { return false }
        return (v as? Bool) ?? false
    }

    private func setBool(_ attr: String, _ on: Bool) throws(AXWindowError) {
        let e = AXUIElementSetAttributeValue(element, attr as CFString, on as CFBoolean)
        if e != .success { throw AXWindowError(e) }
    }
}
