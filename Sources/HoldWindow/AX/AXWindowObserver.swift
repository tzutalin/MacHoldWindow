import ApplicationServices
import Foundation

/// Subscribes to AX notifications for one window on the main run loop.
final class AXWindowObserver {
    private var observer: AXObserver?
    private let element: AXUIElement
    private let notifications: [String]
    private let box: Box

    private final class Box: @unchecked Sendable {
        let handler: @MainActor (String) -> Void
        init(_ h: @escaping @MainActor (String) -> Void) { handler = h }
    }

    init(window: AXWindow, notifications: [String],
         handler: @escaping @MainActor (String) -> Void) throws(AXWindowError) {
        element = window.element
        self.notifications = notifications
        box = Box(handler)

        var obs: AXObserver?
        let callback: AXObserverCallback = { _, _, name, refcon in
            guard let refcon else { return }
            let box = Unmanaged<Box>.fromOpaque(refcon).takeUnretainedValue()
            let n = name as String
            MainActor.assumeIsolated { box.handler(n) }
        }
        let e = AXObserverCreate(window.pid, callback, &obs)
        guard e == .success, let obs else { throw AXWindowError(e) }
        let refcon = Unmanaged.passUnretained(box).toOpaque()
        for n in notifications {
            let r = AXObserverAddNotification(obs, element, n as CFString, refcon)
            if r != .success && r != .notificationAlreadyRegistered {
                throw AXWindowError(r)
            }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        observer = obs
    }

    func invalidate() {
        guard let obs = observer else { return }
        for n in notifications { AXObserverRemoveNotification(obs, element, n as CFString) }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        observer = nil
    }

    deinit { invalidate() }
}
