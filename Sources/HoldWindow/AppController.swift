import AppKit
import os
import HoldWindowCore

let log = Logger(subsystem: "com.tzutalin.HoldWindow", category: "app")

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let debugMenu = NSMenu(title: "Debug")
    private(set) var adoptItem: NSMenuItem!
    /// Back-to-front order.
    private(set) var frames: [FrameController] = [] {
        didSet { arrangeOverview?.holdersChanged() }
    }
    private var dragDetector: DragDetector?
    private var reRaiseDisabled = false
    private var pinTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var arrangeOverview: ArrangeOverviewWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.dashed",
                                           accessibilityDescription: "HoldWindow")
        statusItem.menu = buildMenu()
        PermissionGate.onCreateFrame = { [weak self] in self?.newFrame() }
        PermissionGate.ensureTrusted { }
        dragDetector = DragDetector { [weak self] in self?.frames ?? [] }
        observeWorkspace()
        #if DEBUG
        // Test hook: `open HoldWindow.app --args --new-frame [--new-frame]`.
        for arg in CommandLine.arguments where arg == "--new-frame" { newFrame() }
        // Test hook: `--setup-guide` opens the setup guide even when already trusted.
        if CommandLine.arguments.contains("--setup-guide") { PermissionGate.showGuide() }
        if let i = CommandLine.arguments.firstIndex(of: "--render-arrange"), i + 1 < CommandLine.arguments.count {
            ArrangeOverviewWindow().render(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])
                .appendingPathComponent("arrange.png"))
            NSApp.terminate(nil)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--render-guide"), i + 1 < CommandLine.arguments.count {
            PermissionGate.renderGuide(to: CommandLine.arguments[i + 1])
            NSApp.terminate(nil)
        }
        #endif
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(item(L("New Holder"), #selector(newFrame), "n"))
        menu.addItem(item(L("Arrange Holders…"), #selector(arrangeHolders)))
        menu.addItem(.separator())
        adoptItem = NSMenuItem(title: L("Adopt Window…"), action: nil, keyEquivalent: "")
        adoptItem.submenu = NSMenu(title: L("Adopt Window…"))
        menu.addItem(adoptItem)
        #if DEBUG
        let debug = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
        debug.submenu = debugMenu
        menu.addItem(debug)
        debugMenu.addItem(item("Nudge Focused Window (3s)", #selector(nudge)))
        debugMenu.addItem(item("Raise Test (3s)", #selector(raiseTest)))
        #endif
        menu.addItem(.separator())
        menu.addItem(item(L("Permissions Guide…"), #selector(showPermissionsGuide)))
        let help = NSMenuItem(title: L("Help"), action: nil, keyEquivalent: "")
        help.submenu = NSMenu(title: L("Help"))
        for link in Links.allCases {
            let i = item(link.title, #selector(openLink(_:)))
            i.representedObject = link.url
            help.submenu?.addItem(i)
        }
        help.submenu?.addItem(.separator())
        let version = NSMenuItem(title: L("HoldWindow %@", Links.appVersion), action: nil, keyEquivalent: "")
        version.isEnabled = false
        help.submenu?.addItem(version)
        menu.addItem(help)
        menu.addItem(.separator())
        menu.addItem(item(L("Quit HoldWindow"), #selector(quit), "q"))
        return menu
    }

    @objc func openLink(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc func newFrame() {
        let screen = Self.screenUnderMouse()
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = CGSize(width: 640, height: 400)
        // Offset each extra frame on this screen so repeated New Holder clicks don't stack exactly.
        let n = CGFloat(frames.filter { visible.contains(CGPoint(x: $0.content.midX, y: $0.content.midY)) }.count % 8)
        let content = CGRect(x: visible.midX - size.width / 2 + 28 * n,
                             y: visible.midY - size.height / 2 - 28 * n,
                             width: size.width, height: size.height)
        newHolder(content: content)
    }

    @discardableResult
    func newHolder(content: CGRect) -> FrameController {
        let frame = FrameController(content: content)
        frame.onClose = { [weak self] f in self?.frames.removeAll { $0 === f } }
        frame.onArrange = { [weak self] f in self?.showArrange(on: f.screen) }
        frames.append(frame)
        return frame
    }

    // MARK: - Arrange Holders

    @objc func arrangeHolders() { showArrange(on: Self.screenUnderMouse()) }

    /// Holders that Arrange may move on `screen`: showing (or empty) and centered there.
    func arrangeableHolders(on screen: NSScreen) -> [FrameController] {
        frames.filter { $0.isArrangeable && $0.screen == screen }
    }

    /// Carries out the user's choice. Blocks are sized for the minimum sizes windows have
    /// refused before. A window may refuse a size for the first time during this arrange, so
    /// once the windows have settled, the blocks are fitted again if any minimum changed.
    func arrange(_ request: ArrangeRequest) {
        let before = minimums(request.order)
        let created = apply(Arrangement.plan(order: request.order, count: request.count, shape: request.shape,
                                             in: request.visible, minimums: before))
        let ids = request.order.filter { id in frames.contains { $0.id == id } }.prefix(request.count)
            + created.map(\.id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            let after = minimums(Array(ids))
            guard after != before.filter({ ids.contains($0.key) }) else { return }
            log.info("arrange: a window refused its block; fitting again")
            apply(Arrangement.plan(order: Array(ids), count: request.count, shape: request.shape,
                                   in: request.visible, minimums: after))
        }
    }

    /// Runs a plan in the order close, move, create and returns the new holders. Closing only
    /// releases windows (they stay where they are). Created holders are empty, and nothing
    /// adopts a window except the user's own drag, so the order is not critical for safety;
    /// it keeps the holder count from briefly exceeding the plan. A holder that has closed
    /// since the plan was made is skipped.
    @discardableResult
    func apply(_ plan: ArrangePlan<UUID>) -> [FrameController] {
        for id in plan.closes { frames.first { $0.id == id }?.close() }
        for move in plan.moves { frames.first { $0.id == move.id }?.setContent(move.content, notify: true) }
        let created = plan.creates.map { newHolder(content: $0) }
        log.info("arranged: moved \(plan.moves.count), created \(plan.creates.count), closed \(plan.closes.count)")
        return created
    }

    /// Known minimum content sizes of these holders' windows (only those that refused a size).
    private func minimums(_ ids: [UUID]) -> [UUID: CGSize] {
        var result: [UUID: CGSize] = [:]
        for f in frames where ids.contains(f.id) && f.minimumContent != .zero { result[f.id] = f.minimumContent }
        return result
    }

    func showArrange(on screen: NSScreen?) {
        guard let screen = screen ?? NSScreen.main else { return }
        let overview = arrangeOverview ?? ArrangeOverviewWindow()
        arrangeOverview = overview
        overview.itemsProvider = { [weak self] screen in
            (self?.arrangeableHolders(on: screen) ?? []).map {
                ArrangeItem(id: $0.id, rect: $0.wholeRect, isEmpty: $0.isEmpty, isPinned: $0.isPinned,
                            name: $0.displayName, minimum: $0.minimumContent)
            }
        }
        overview.onArrange = { [weak self] in self?.arrange($0) }
        overview.show(on: screen)
    }

    /// The display the user is pointing at. The menu bar sits on the screen's top edge,
    /// which `CGRect.contains` excludes, so the test is widened by a point.
    static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(mouse) } ?? NSScreen.main
    }

    @objc func nudge() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            guard let w = WindowCatalog.focusedWindowOfFrontmostApp(), let f = w.frame else {
                log.error("nudge: no focused window"); return
            }
            log.info("nudge: \(w.title ?? "?", privacy: .private) frame=\(String(describing: f), privacy: .public) fs=\(w.isFullScreen)")
            do { try w.setFrame(f.offsetBy(dx: 40, dy: -40)) } catch {
                log.error("nudge failed: \(String(describing: error), privacy: .public)")
            }
            log.info("nudge: after=\(String(describing: w.frame), privacy: .public)")
        }
    }

    private var raiseTestObserver: NSObjectProtocol?

    /// Spike: after 3s, captures the focused window W. From then on, whenever another
    /// app activates, re-raises W without activating it and logs the frontmost app
    /// before and after, so we can see whether focus was stolen.
    @objc func raiseTest() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, let w = WindowCatalog.focusedWindowOfFrontmostApp() else {
                log.error("raiseTest: no focused window"); return
            }
            log.info("raiseTest: watching \(w.title ?? "?", privacy: .private) pid=\(w.pid)")
            if let o = raiseTestObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
            raiseTestObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let app, app.processIdentifier != w.pid,
                      app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    let before = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
                    let result: String
                    do { try WindowRaiser.raiseWithoutActivating(w); result = "ok" }
                    catch { result = String(describing: error) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        let after = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
                        log.info("raiseTest: raise=\(result, privacy: .public) frontmost before=\(before, privacy: .public) after=\(after, privacy: .public) focusKept=\(before == after)")
                    }
                }
            }
        }
    }

    // MARK: - Adopt Window… submenu

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu, let sub = adoptItem.submenu else { return }
        sub.removeAllItems()
        let hasEmpty = frames.contains(where: \.isEmpty)
        adoptItem.isEnabled = hasEmpty
        guard hasEmpty else { return }
        let hosted = frames.compactMap { $0.hosted?.window }
        let candidates = WindowCatalog.adoptableWindows().filter { c in
            !hosted.contains { $0.isSameWindow(as: c.window) }
        }
        if candidates.isEmpty {
            let none = NSMenuItem(title: L("No windows"), action: nil, keyEquivalent: "")
            none.isEnabled = false
            sub.addItem(none)
        }
        for c in candidates {
            let i = item("\(c.appName) — \(c.title)", #selector(adoptChosen(_:)))
            i.representedObject = c.window
            sub.addItem(i)
        }
    }

    @objc private func adoptChosen(_ sender: NSMenuItem) {
        guard let w = sender.representedObject as? AXWindow,
              let frame = frames.last(where: \.isEmpty) else { return }
        frame.adopt(w)
    }

    // MARK: - Re-raise and visibility

    private func observeWorkspace() {
        let nc = NSWorkspace.shared.notificationCenter
        startPinTimer()
        for name in [NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification] {
            workspaceObservers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Window-server state settles a moment after these notifications.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    MainActor.assumeIsolated { self?.frames.forEach { $0.refreshVisibility() } }
                }
            })
        }
    }

    /// Polls the stacking order and re-raises pinned windows that something covers.
    private func startPinTimer() {
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.enforcePins() }
        }
        RunLoop.main.add(t, forMode: .common)
        pinTimer = t
    }

    private func enforcePins() {
        guard !reRaiseDisabled else { return }
        let pinned = frames.filter { $0.isPinned && !$0.isEmpty }
        guard !pinned.isEmpty else { return }
        let pinnedWindows = pinned.compactMap { $0.hosted?.window }
        let mouseDown = MouseMonitor.shared.isLeftButtonDown
        let now = ProcessInfo.processInfo.systemUptime
        for f in pinned {
            guard let h = f.hosted, !h.isChromeHidden, let target = h.window.frame else { continue }
            // Other pinned windows don't count, so two overlapping pins never fight.
            let others = pinnedWindows.filter { !$0.isSameWindow(as: h.window) }
            let covered = WindowCatalog.windowsAbove(h.window, ignoring: others)
                .map { PinGuard.isCovered(target, byWindowsAbove: $0) } ?? false
            switch f.pinGuard.tick(covered: covered, mouseDown: mouseDown, now: now) {
            case .none:
                break
            case .raise:
                do {
                    try WindowRaiser.raiseWithoutActivating(h.window)
                    f.bringChromeToFront()
                } catch .cannotComplete {
                    disableReRaise()
                } catch {
                    log.error("re-raise failed: \(String(describing: error), privacy: .public)")
                }
            case .showMirror:
                log.info("pinned window still covered; showing live mirror")
                f.showMirror()
            case .hideMirror:
                f.hideMirror()
            }
        }
    }

    private func disableReRaise() {
        guard !reRaiseDisabled else { return }
        reRaiseDisabled = true
        let alert = NSAlert()
        alert.messageText = L("Auto re-raise isn't possible on this Mac without stealing focus; click the holder's bar to bring the window forward.")
        alert.runModal()
    }

    /// Opening HoldWindow again (Finder, Launchpad, Spotlight) while it runs shows the
    /// menu-bar menu at the pointer, so the app stays reachable when its icon is hidden
    /// (menu bar full or behind the notch, or turned off in System Settings › Menu Bar).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem.menu?.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        frames.forEach { $0.release() }
    }

    @objc func showPermissionsGuide() { PermissionGate.showGuide() }

    @objc func quit() { NSApp.terminate(nil) }
}
