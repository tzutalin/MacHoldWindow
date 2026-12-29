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
