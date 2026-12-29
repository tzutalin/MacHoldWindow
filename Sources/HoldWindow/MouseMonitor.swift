import AppKit

/// Left-mouse events from every app (global monitor) and from our own windows
/// (local monitor). Points are AppKit global coordinates. Handlers run in
/// subscription order.
@MainActor
final class MouseMonitor {
    static let shared = MouseMonitor()

    enum Event { case down(CGPoint), dragged(CGPoint), up(CGPoint) }

    private var handlers: [(id: Int, handler: (Event) -> Void)] = []
    private var nextID = 0
    private var monitors: [Any] = []

    var isLeftButtonDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    private init() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { e in
            let type = e.type
            MainActor.assumeIsolated { MouseMonitor.shared.dispatch(type) }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { e in
            MainActor.assumeIsolated { MouseMonitor.shared.dispatch(e.type) }
            return e
        }) { monitors.append(l) }
    }

    /// Returns a token; the subscription ends when the token is released.
    func subscribe(_ handler: @escaping (Event) -> Void) -> AnyObject {
        nextID += 1
        handlers.append((nextID, handler))
        return Token(id: nextID)
    }

    fileprivate func unsubscribe(_ id: Int) { handlers.removeAll { $0.id == id } }

    private func dispatch(_ type: NSEvent.EventType) {
        let p = NSEvent.mouseLocation
        let event: Event
        switch type {
        case .leftMouseDown: event = .down(p)
        case .leftMouseDragged: event = .dragged(p)
        case .leftMouseUp: event = .up(p)
        default: return
        }
        for h in handlers { h.handler(event) }
    }

    @MainActor
    private final class Token {
        let id: Int
        init(id: Int) { self.id = id }
        isolated deinit { MouseMonitor.shared.unsubscribe(id) }
    }
}
