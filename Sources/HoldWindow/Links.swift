import Foundation

/// Public pages linked from the Help menu. They live on the project's GitHub Pages site.
enum Links: CaseIterable {
    case website, privacy, reportBug

    static let base = "https://tzutalin.github.io/MacHoldWindow/"

    var title: String {
        switch self {
        case .website: L("HoldWindow Website")
        case .privacy: L("Privacy Policy")
        case .reportBug: L("Report a Bug…")
        }
    }

    var url: URL {
        switch self {
        case .website: URL(string: Self.base)!
        case .privacy: URL(string: Self.base + "privacy.html")!
        case .reportBug: URL(string: Self.base + "support.html")!
        }
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
