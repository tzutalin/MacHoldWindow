import AppKit

/// Looks up a user-facing string in Resources/<lang>.lproj/Localizable.strings.
/// The key is the English text; a missing translation falls back to it.
/// `scripts/check-strings.py` keeps every language in step with en.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// Same, with `String(format:)` arguments (`%@`, `%lld`).
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: .current, arguments: args)
}

/// Whether the language HoldWindow is showing is written right to left (Arabic, Hebrew, Urdu…).
/// Taken from the localization in use, not `NSApp.userInterfaceLayoutDirection`: for an app
/// launched with only its language set (`-AppleLanguages`, or per-app language in System
/// Settings while the system stays left to right), AppKit still reports left to right.
let isRightToLeft: Bool = {
    let lang = Bundle.main.preferredLocalizations.first ?? "en"
    return NSLocale.characterDirection(forLanguage: lang) == .rightToLeft
}()

/// Mirrors a view tree for a right-to-left language. Stack views and leading/trailing
/// constraints follow each view's own `userInterfaceLayoutDirection`.
@MainActor
func applyLayoutDirection(_ view: NSView) {
    guard isRightToLeft else { return }
    view.userInterfaceLayoutDirection = .rightToLeft
    view.subviews.forEach(applyLayoutDirection)
}
