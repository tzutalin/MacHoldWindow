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
    private(set) var frames: [FrameController] = []
    private var dragDetector: DragDetector?
    private var activationID = 0
    private var reRaiseDisabled = false
    private var deferredTokens: [AnyObject] = []
    private var workspaceObservers: [NSObjectProtocol] = []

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
        if let i = CommandLine.arguments.firstIndex(of: "--render-guide"), i + 1 < CommandLine.arguments.count {
            PermissionGate.renderGuide(to: CommandLine.arguments[i + 1])
            NSApp.terminate(nil)
        }
        #endif
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(item("New Frame", #selector(newFrame), "n"))
        menu.addItem(.separator())
        adoptItem = NSMenuItem(title: "Adopt Window…", action: nil, keyEquivalent: "")
        adoptItem.submenu = NSMenu(title: "Adopt Window…")
        menu.addItem(adoptItem)
        #if DEBUG
        let debug = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
        debug.submenu = debugMenu
        menu.addItem(debug)
        debugMenu.addItem(item("Nudge Focused Window (3s)", #selector(nudge)))
        debugMenu.addItem(item("Raise Test (3s)", #selector(raiseTest)))
        #endif
        menu.addItem(.separator())
        menu.addItem(item("Permissions Guide…", #selector(showPermissionsGuide)))
        let help = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        help.submenu = NSMenu(title: "Help")
        for link in Links.allCases {
            let i = item(link.title, #selector(openLink(_:)))
            i.representedObject = link.url
            help.submenu?.addItem(i)
        }
        help.submenu?.addItem(.separator())
        let version = NSMenuItem(title: "HoldWindow \(Links.appVersion)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        help.submenu?.addItem(version)
        menu.addItem(help)
        menu.addItem(.separator())
        menu.addItem(item("Quit HoldWindow", #selector(quit), "q"))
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
        // Offset each extra frame on this screen so repeated New Frame clicks don't stack exactly.
        let n = CGFloat(frames.filter { visible.contains(CGPoint(x: $0.content.midX, y: $0.content.midY)) }.count % 8)
        let content = CGRect(x: visible.midX - size.width / 2 + 28 * n,
                             y: visible.midY - size.height / 2 - 28 * n,
                             width: size.width, height: size.height)
        let frame = FrameController(content: content)
        frame.onClose = { [weak self] f in self?.frames.removeAll { $0 === f } }
        frames.append(frame)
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
            let none = NSMenuItem(title: "No windows", action: nil, keyEquivalent: "")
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
        workspaceObservers.append(nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                .processIdentifier ?? 0
            MainActor.assumeIsolated { self?.appActivated(pid: pid) }
        })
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

    private func appActivated(pid: pid_t) {
        activationID += 1
        let id = activationID
        guard !reRaiseDisabled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            for f in frames where f.isPinned && !f.isEmpty {
                decideReRaise(f, activatedPID: pid, activationID: id, mouseDown: MouseMonitor.shared.isLeftButtonDown)
            }
        }
    }

    private func decideReRaise(_ f: FrameController, activatedPID: pid_t, activationID id: Int, mouseDown: Bool) {
        guard !reRaiseDisabled, let h = f.hosted else { return }
        let ctx = ReRaisePolicy.Context(
            isPinned: f.isPinned, hostedPID: h.window.pid, activatedPID: activatedPID,
            ownPID: ProcessInfo.processInfo.processIdentifier, mouseDown: mouseDown,
            windowOnScreen: WindowCatalog.isOnScreen(h.window), activationID: id)
        switch f.reRaise.decide(ctx) {
        case .skip:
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
        case .deferUntilMouseUp:
            var token: AnyObject?
            token = MouseMonitor.shared.subscribe { [weak self, weak f] event in
                guard case .up = event, let self else { return }
                deferredTokens.removeAll { $0 === token }
                token = nil
                if let f { decideReRaise(f, activatedPID: activatedPID, activationID: id, mouseDown: false) }
            }
            if let token { deferredTokens.append(token) }
        }
    }

    private func disableReRaise() {
        guard !reRaiseDisabled else { return }
        reRaiseDisabled = true
        let alert = NSAlert()
        alert.messageText = "Auto re-raise isn't possible on this Mac without stealing focus; click the frame's bar to bring the window forward."
        alert.runModal()
    }

    func applicationWillTerminate(_ notification: Notification) {
        frames.forEach { $0.release() }
    }

    @objc func showPermissionsGuide() { PermissionGate.showGuide() }

    @objc func quit() { NSApp.terminate(nil) }
}
