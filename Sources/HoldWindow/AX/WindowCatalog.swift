import AppKit
import ApplicationServices

/// Finding other apps' windows.
enum WindowCatalog {
    private static var ownPID: pid_t { ProcessInfo.processInfo.processIdentifier }

    static func focusedWindowOfFrontmostApp() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ownPID else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return AXWindow(element: v as! AXUIElement, pid: app.processIdentifier)
    }

    static func adoptableWindows() -> [(appName: String, title: String, window: AXWindow)] {
        var result: [(String, String, AXWindow)] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownPID {
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var v: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &v) == .success,
                  let windows = v as? [AXUIElement] else { continue }
            for el in windows {
                var sub: CFTypeRef?
                AXUIElementCopyAttributeValue(el, kAXSubroleAttribute as CFString, &sub)
                guard (sub as? String) == kAXStandardWindowSubrole as String else { continue }
                let w = AXWindow(element: el, pid: app.processIdentifier)
                result.append((app.localizedName ?? "App", w.title ?? "Untitled", w))
            }
        }
        return result
    }

    /// Frames (AppKit coordinates) of other apps' normal windows stacked above `w`,
    /// front to back, skipping `ignoring`. nil when `w` isn't on screen.
    static func windowsAbove(_ w: AXWindow, ignoring: [AXWindow] = []) -> [CGRect]? {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]],
              let target = w.frame else { return nil }
        let screenHeight = NSScreen.screens.first?.frame.height ?? 0
        func appKitRect(_ e: [String: Any]) -> CGRect? {
            guard let b = e[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b) else { return nil }
            return CGRect(x: r.minX, y: screenHeight - r.maxY, width: r.width, height: r.height)
        }
        func matches(_ e: [String: Any], _ x: AXWindow, _ f: CGRect) -> Bool {
            guard (e[kCGWindowOwnerPID as String] as? pid_t) == x.pid, let r = appKitRect(e) else { return false }
            return abs(r.minX - f.minX) < 2 && abs(r.maxY - f.maxY) < 2
        }
        guard let index = info.firstIndex(where: { matches($0, w, target) }) else { return nil }
        let ignored = ignoring.compactMap { x in x.frame.map { (x, $0) } }
        return info[..<index].compactMap { e in
            guard (e[kCGWindowLayer as String] as? Int) == 0,
                  (e[kCGWindowOwnerPID as String] as? pid_t) != ownPID,
                  (e[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  !ignored.contains(where: { matches(e, $0.0, $0.1) }) else { return nil }
            return appKitRect(e)
        }
    }

    /// The window-server number of `w` (for ScreenCaptureKit), matched by pid + bounds.
    static func windowID(of w: AXWindow) -> CGWindowID? {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]],
              let frame = w.frame else { return nil }
        let top = (NSScreen.screens.first?.frame.height ?? 0) - frame.maxY
        let entry = info.first { e in
            guard (e[kCGWindowOwnerPID as String] as? pid_t) == w.pid,
                  let b = e[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b) else { return false }
            return abs(r.minX - frame.minX) < 2 && abs(r.minY - top) < 2
        }
        return (entry?[kCGWindowNumber as String] as? NSNumber).map { CGWindowID($0.uint32Value) }
    }

    static func isOnScreen(_ w: AXWindow) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return true }
        // Match by owner pid + bounds: AX exposes no public window-number lookup.
        guard let frame = w.frame else { return false }
        let axFrame = CGRect(x: frame.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - frame.maxY,
                             width: frame.width, height: frame.height)
        return info.contains { entry in
            guard (entry[kCGWindowOwnerPID as String] as? pid_t) == w.pid,
                  let b = entry[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b) else { return false }
            return abs(r.minX - axFrame.minX) < 2 && abs(r.minY - axFrame.minY) < 2
        }
    }
}
