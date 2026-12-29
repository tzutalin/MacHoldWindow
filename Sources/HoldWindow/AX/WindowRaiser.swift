import ApplicationServices

/// Puts another app's window on top without activating that app, so keyboard focus
/// stays where the user put it.
///
/// Strategy (see docs/superpowers/notes/raise-spike.md): `kAXRaiseAction` only.
/// Never calls `NSRunningApplication.activate`.
enum WindowRaiser {
    static func raiseWithoutActivating(_ w: AXWindow) throws(AXWindowError) {
        try w.raise()
    }
}
