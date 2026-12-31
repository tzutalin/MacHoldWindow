import AppKit
import ApplicationServices
import HoldWindowCore

/// Binds one adopted window to its frame: carries out SyncEngine and FullScreenGate
/// decisions against the real window.
@MainActor
final class HostedWindow {
    let window: AXWindow
    var onRelease: (() -> Void)?
    /// Called when the window may have changed visibility (minimized, restored).
    var onVisibilityChange: (() -> Void)?
    /// While true (window off-screen), we never snap the window back.
    var isChromeHidden = false
    /// The smallest size this window has insisted on (0 = never refused one).
    var minimumSize: CGSize { engine.minimumSize }

    private var engine: SyncEngine
    private var gate = FullScreenGate()
    private weak var frame: FrameController?
    private var observer: AXWindowObserver?
    private var mouseToken: AnyObject?
    private var terminateObserver: NSObjectProtocol?
    private var pollTimer: Timer?
    private var gestureOnWindow = false
    private var pendingContent: CGRect?
    private var stopped = false

    init(window: AXWindow, content: CGRect, frame: FrameController) throws(AXWindowError) {
        self.window = window
        self.frame = frame
        engine = SyncEngine(content: content)

        if window.isMinimized { try? window.setMinimized(false) }
        if gate.observed(isFullScreen: window.isFullScreen) == .exitFullScreen {
            // Fit once the exit animation finishes (see checkFullScreen).
            try window.setFullScreen(false)
        } else {
            _ = engine.frameChanged(to: content)
            try window.setFrame(content)
            if let actual = window.frame { perform(engine.windowAccepted(actual: actual)) }
        }

        observer = try AXWindowObserver(window: window, notifications: [
            kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification,
            kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        ]) { [weak self] name in self?.handle(name) }

        mouseToken = MouseMonitor.shared.subscribe { [weak self] in self?.handle($0) }

        let pid = window.pid
        terminateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.processIdentifier == pid else { return }
            MainActor.assumeIsolated { self?.release() }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkFullScreen() }
        }
    }

    /// The user moved/resized our chrome. Coalesced to at most one window update per frame.
    func frameDidChange(to content: CGRect) {
        let scheduled = pendingContent != nil
        pendingContent = content
        guard !scheduled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in
            guard let self, let c = pendingContent else { return }
            pendingContent = nil
            perform(engine.frameChanged(to: c))
        }
    }

    func refit() { perform(engine.frameChanged(to: engine.content)) }

    /// Stops observing. The window stays where it is.
    func stop() {
        guard !stopped else { return }
        stopped = true
        observer?.invalidate(); observer = nil
        mouseToken = nil
        pollTimer?.invalidate(); pollTimer = nil
        if let o = terminateObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        terminateObserver = nil
    }

    // MARK: - Private

    private func release() {
        guard !stopped else { return }
        stop()
        onRelease?()
    }

    private func handle(_ notification: String) {
        guard !stopped else { return }
        switch notification {
        case kAXUIElementDestroyedNotification:
            release()
        case kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification:
            onVisibilityChange?()
        default:
            checkFullScreen()
            guard !gate.isTransitioning, let f = window.frame else { return }
            let userGesture = gestureOnWindow && MouseMonitor.shared.isLeftButtonDown
            perform(engine.windowChanged(to: f, userGesture: userGesture))
        }
    }

    private func handle(_ event: MouseMonitor.Event) {
        guard !stopped else { return }
        switch event {
        case .down(let p):
            gestureOnWindow = window.frame?.contains(p) ?? false
        case .up(let p):
            if gestureOnWindow { perform(engine.mouseUp(cursor: p)) }
            gestureOnWindow = false
        case .dragged:
            break
        }
    }

    private func checkFullScreen() {
        guard !stopped else { return }
        switch gate.observed(isFullScreen: window.isFullScreen) {
        case .none: break
        case .exitFullScreen:
            do { try window.setFullScreen(false) } catch { handleError(error) }
        case .refitAfterExit:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                guard let self, !stopped else { return }
                // The Space change hid the chrome while the window was on its
                // full-screen Space; show it again (and allow the refit) now.
                onVisibilityChange?()
                refit()
                try? WindowRaiser.raiseWithoutActivating(window)
                frame?.bringChromeToFront()
            }
        }
    }

    private func perform(_ command: SyncEngine.Command) {
        guard !stopped else { return }
        switch command {
        case .none:
            break
        case .setWindow(let r):
            guard !isChromeHidden else { return }
            do { try window.setFrame(r) } catch { handleError(error); return }
            if let actual = window.frame { perform(engine.windowAccepted(actual: actual)) }
        case .setContent(let r):
            frame?.setContent(r, notify: false)
        case .release:
            release()
        }
    }

    private func handleError(_ error: AXWindowError) {
        switch error {
        case .apiDisabled:
            release()
            PermissionGate.ensureTrusted { }
        case .invalidElement:
            release()
        default:
            break  // transient; the next observation retries
        }
    }
}
