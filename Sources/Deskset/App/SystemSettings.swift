import AppKit
import DesksetCore

/// Reads the macOS preferences Deskset depends on and opens the matching
/// System Settings panes.
enum SystemSettings {
    static func unmetRequirements() -> [SystemRequirement] {
        let spans = boolPreference("spans-displays", domain: "com.apple.spaces")
        let mru = boolPreference("mru-spaces", domain: "com.apple.dock")
        return SystemRequirementCheck.unmet(spansDisplays: spans, mruSpaces: mru)
    }

    static func openAccessibilityPrivacy() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openDesktopAndDock() {
        open("x-apple.systempreferences:com.apple.Desktop-Settings.extension")
    }

    static func openLoginItems() {
        open("x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
    }

    private static func boolPreference(_ key: String, domain: String) -> Bool? {
        CFPreferencesAppSynchronize(domain as CFString)
        guard let value = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else {
            return nil
        }
        return (value as? NSNumber)?.boolValue
    }

    private static func open(_ string: String) {
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }
}
