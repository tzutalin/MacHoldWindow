import AppKit
import HoldWindowCore

/// One frame: owns its chrome panels and (once hosting) its hosted window.
@MainActor
final class FrameController: NSObject, NSWindowDelegate {
    let id = UUID()
    private(set) var content: CGRect
    var onClose: ((FrameController) -> Void)?
    var onContentChange: ((CGRect) -> Void)?

    private let bar = HandleBarPanel()
    private let body = BodyPanel()
    private let mirror = WindowMirror()
    private var applying = false
    private var chromeVisible = true
    private var errorWork: DispatchWorkItem?

    var isPinned = false {
        didSet {
            let level: NSWindow.Level = isPinned ? .floating : .normal
            body.level = level
            bar.level = level
            let behavior: NSWindow.CollectionBehavior = isPinned ? [.fullScreenAuxiliary] : []
            body.collectionBehavior = behavior
            bar.collectionBehavior = behavior
            bar.setPinned(isPinned)
            if isPinned {
                PermissionGate.suggestMirrorIfNeeded()
            } else {
                hideMirror()
            }
            if chromeVisible { bar.orderFrontRegardless() }
        }
    }

    private(set) var hosted: HostedWindow?
    /// Keeps the hosted window on top while the frame is pinned.
    var pinGuard = PinGuard()

    var isEmpty: Bool { hosted == nil }
    /// Called when the user picks "Arrange Holders…" from this holder's layout menu.
    var onArrange: ((FrameController) -> Void)?
    /// The whole holder: content plus the bar above it.
    var wholeRect: CGRect { content.union(FrameLayout.handleBarRect(forContent: content)) }
    /// Empty holders on the current Space, and hosted ones whose window is showing, take part in Arrange.
    var isArrangeable: Bool { hosted.map { !$0.isChromeHidden } ?? bar.isOnActiveSpace }
    /// What the Arrange overview calls this holder.
    var displayName: String {
        guard let pid = hostedPID else { return L("Empty holder") }
        return NSRunningApplication(processIdentifier: pid)?.localizedName ?? L("App")
    }
    /// The screen containing the holder's center, else the one it overlaps most.
    var screen: NSScreen? {
        let whole = wholeRect
        let center = CGPoint(x: whole.midX, y: whole.midY)
        return NSScreen.screens.first(where: { $0.frame.contains(center) })
            ?? NSScreen.screens.max(by: { $0.frame.intersection(whole).area < $1.frame.intersection(whole).area })
            ?? NSScreen.main
    }
    var hostedPID: pid_t? { hosted?.window.pid }
    /// The smallest content size the hosted window accepts, as far as we've seen.
    var minimumContent: CGSize { hosted?.minimumSize ?? .zero }

    init(content: CGRect) {
        self.content = content
        super.init()
        body.delegate = self
        bar.onButton = { [weak self] in self?.handle($0) }
        bar.onSnap = { [weak self] in self?.snap(to: $0) }
        bar.onArrange = { [weak self] in self.map { $0.onArrange?($0) } }
        bar.onDrag = { [weak self] origin in
            guard let self else { return }
            setContent(FrameLayout.contentRect(handleBarOrigin: origin, contentSize: self.content.size),
                       notify: true)
        }
        bar.onGripDrag = { [weak self] dx, dy in
            guard let self else { return }
            let size = CGSize(width: max(BodyPanel.minSize.width, self.content.width + dx),
                              height: max(BodyPanel.minSize.height, self.content.height - dy))
            setContent(FrameLayout.anchoredTop(self.content, newSize: size), notify: true)
        }
        bar.onBackgroundClick = { [weak self] in self?.bringHostedForward() }
        mirror.onClick = { [weak self] in self?.bringHostedForward() }
        mirror.onFirstFrame = { [weak self] in self?.bar.orderFrontRegardless() }
        layout()
        body.orderFrontRegardless()
        bar.orderFrontRegardless()
    }

    /// Fits `w` into this frame. On refusal the frame stays empty and shows why.
    func adopt(_ w: AXWindow) {
        release()
        do {
            let h = try HostedWindow(window: w, content: content, frame: self)
            h.onRelease = { [weak self, weak h] in
                guard let self, let h, hosted === h else { return }
                hideMirror()
                hosted = nil
                bar.isHosting = false
                setChromeVisible(true)
            }
            h.onVisibilityChange = { [weak self] in self?.refreshVisibility() }
            hosted = h
            bar.isHosting = true
            body.orderOut(nil)
            try? WindowRaiser.raiseWithoutActivating(w)
            bar.orderFrontRegardless()
            log.info("adopted \(w.title ?? "?", privacy: .private) pid=\(w.pid)")
        } catch .apiDisabled {
            PermissionGate.ensureTrusted { }
        } catch {
            log.error("adopt failed: \(String(describing: error), privacy: .public)")
            showError(L("This app's windows can't be hosted"))
        }
    }

    /// Stops hosting; the window stays where it is.
    func release() {
        guard let h = hosted else { return }
        hideMirror()
        hosted = nil
        bar.isHosting = false
        h.stop()
        setChromeVisible(true)
    }

    /// Shows the chrome only while the hosted window is actually on screen.
    func refreshVisibility() {
        guard let h = hosted else { setChromeVisible(true); return }
        let visible = WindowCatalog.isOnScreen(h.window)
        h.isChromeHidden = !visible
        setChromeVisible(visible)
    }

    /// `notify: true` when the user changed our chrome (the hosted window must follow);
    /// `notify: false` when the window drove the change and we only reposition.
    func setContent(_ r: CGRect, notify: Bool) {
        content = r
        layout()
        if notify {
            hosted?.frameDidChange(to: r)
            onContentChange?(r)
        }
    }

    /// Keeps the bar above the hosted window (and its mirror) after it is raised.
    func bringChromeToFront() {
        guard chromeVisible else { return }
        mirror.orderFront()
        bar.orderFrontRegardless()
    }

    /// Shows a live copy of the hosted window above whatever covers it.
    func showMirror() {
        guard let h = hosted, isPinned, chromeVisible else { return }
        mirror.show(h.window, over: content, level: .floating)
        bar.orderFrontRegardless()
    }

    func hideMirror() {
        mirror.hide()
        pinGuard.reset()
    }

    func setHighlighted(_ on: Bool) { body.isHighlighted = on }

    func showError(_ message: String) {
        body.showMessage(message)
        errorWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.body.showMessage(nil) }
        errorWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }

    func setChromeVisible(_ on: Bool) {
        chromeVisible = on
        if on {
            bar.orderFrontRegardless()
            if isEmpty { body.orderFrontRegardless() } else { body.orderOut(nil) }
        } else {
            hideMirror()
            bar.orderOut(nil); body.orderOut(nil)
        }
    }

    func close() {
        release()
        hideMirror()
        bar.orderOut(nil)
        body.orderOut(nil)
        onClose?(self)
    }

    // MARK: - Private

    /// Moves the frame (and its window) to a preset part of the screen it is on.
    private func snap(to layout: SnapLayout) {
        guard let screen else { return }
        setContent(layout.contentRect(in: screen.visibleFrame), notify: true)
    }

    private func handle(_ button: HandleBarPanel.Button) {
        switch button {
        case .pin: isPinned.toggle()
        case .layout: break   // the bar shows the layout menu itself
        case .close: close()
        case .refit: hosted?.refit()
        case .release: release()
        }
    }

    /// The one place we may activate the hosted app: the user clicked our bar or the mirror.
    private func bringHostedForward() {
        guard let h = hosted else { return }
        hideMirror()
        try? h.window.raise()
        NSRunningApplication(processIdentifier: h.window.pid)?.activate()
        bar.orderFrontRegardless()
    }

    private func layout() {
        applying = true
        defer { applying = false }
        body.setFrame(content, display: true)
        bar.setFrame(FrameLayout.handleBarRect(forContent: content), display: true)
        mirror.setFrame(content)
    }

    func windowDidResize(_ notification: Notification) {
        guard !applying else { return }
        setContent(body.frame, notify: true)
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
