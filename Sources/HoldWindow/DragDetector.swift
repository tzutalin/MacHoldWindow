import AppKit
import HoldWindowCore

/// Watches for another app's window being dragged over an empty frame and adopts
/// it on drop.
@MainActor
final class DragDetector {
    private let frames: () -> [FrameController]
    private var tracker = WindowDragTracker()
    private var captured: AXWindow?
    private var gestureStarted = false
    /// The gesture began on one of our own panels (bar drag, grip): never an adopt.
    private var ownGesture = false
    private var highlighted: UUID?
    private var token: AnyObject?

    init(frames: @escaping () -> [FrameController]) {
        self.frames = frames
        token = MouseMonitor.shared.subscribe { [weak self] in self?.handle($0) }
    }

    private var targets: [DropTarget] {
        frames().filter(\.isEmpty).map { DropTarget(id: $0.id, body: $0.content) }
    }

    private func handle(_ event: MouseMonitor.Event) {
        switch event {
        case .down(let p):
            reset()
            // Ours only if our window is the one actually hit: another app's title
            // bar lying over a frame or the guide must still be draggable in.
            let hit = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0)
            ownGesture = NSApp.window(withWindowNumber: hit) != nil
        case .dragged(let p):
            guard !ownGesture else { return }
            if !gestureStarted {
                gestureStarted = true
                // By the first drag event the clicked app is frontmost; we skip our own pid.
                captured = WindowCatalog.focusedWindowOfFrontmostApp()
            }
            tracker.dragged(windowOrigin: captured?.frame?.origin)
            setHighlight(tracker.hoverTarget(cursor: p, targets: targets))
        case .up(let p):
            let moving = tracker.isMovingWindow
            let target = tracker.mouseUp(cursor: p, targets: targets)
            let window = captured
            log.debug("drop: started=\(self.gestureStarted) own=\(self.ownGesture) captured=\(window != nil) moving=\(moving) target=\(target != nil)")
            let blocked = WindowDragTracker.needsAccessibility(
                started: gestureStarted, ownGesture: ownGesture, hasWindow: window != nil,
                trusted: PermissionGate.isTrusted, cursor: p, targets: targets)
            setHighlight(nil)
            reset()
            if let blocked {
                // The drop can't work without Accessibility: say so on the frame and open
                // the guide, whose "Open System Settings" goes straight to the right pane.
                log.info("drop on a frame without Accessibility: showing the setup guide")
                frames().first { $0.id == blocked }?.showError(L("Turn on Accessibility for HoldWindow to drag windows in"))
                PermissionGate.showGuide()
                return
            }
            guard let target, let window else { return }
            // One main-queue turn later, so a source frame releases this window first.
            DispatchQueue.main.async { [weak self] in self?.adopt(window, into: target) }
        }
    }

    private func adopt(_ window: AXWindow, into id: UUID) {
        let all = frames()
        guard !all.contains(where: { $0.hosted?.window.isSameWindow(as: window) == true }),
              let frame = all.first(where: { $0.id == id && $0.isEmpty }) else { return }
        frame.adopt(window)
    }

    private func setHighlight(_ id: UUID?) {
        guard id != highlighted else { return }
        highlighted = id
        for f in frames() { f.setHighlighted(f.id == id) }
    }

    private func reset() {
        tracker = WindowDragTracker()
        captured = nil
        gestureStarted = false
        ownGesture = false
    }
}
