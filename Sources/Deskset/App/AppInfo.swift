import Foundation

/// Product metadata read from Info.plist so renaming the app or adding a
/// donation/website link never requires code changes.
enum AppInfo {
    static var name: String {
        string("CFBundleDisplayName") ?? string("CFBundleName") ?? "Deskset"
    }

    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "io.github.deskset"
    }

    static var version: String {
        string("CFBundleShortVersionString") ?? "0.0.0"
    }

    static var build: String {
        string("CFBundleVersion") ?? "0"
    }

    static var donationURL: URL? { url("DesksetDonationURL") }
    static var websiteURL: URL? { url("DesksetWebsiteURL") }
    static var supportEmail: String? { string("DesksetSupportEmail") }

    /// Sparkle is only switched on when both a feed and a signing key exist.
    static var isUpdaterConfigured: Bool {
        url("SUFeedURL") != nil && string("SUPublicEDKey") != nil
    }

    static let urlScheme = "deskset"

    private static func string(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func url(_ key: String) -> URL? {
        string(key).flatMap(URL.init(string:))
    }
}
