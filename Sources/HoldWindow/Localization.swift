import Foundation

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
