import Foundation

/// Looks up a localized string from Localizable.strings in the app bundle.
/// Keys are stable identifiers; `scripts/check-localizations.sh` verifies
/// every key used in code exists in every language.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    guard !arguments.isEmpty else {
        return format
    }
    return String(format: format, locale: Locale.current, arguments: arguments)
}

extension LayoutProblem {
    var localizedDescription: String {
        switch self {
        case .accessibilityNotGranted:
            return L("problem.accessibility")
        case .noScreens:
            return L("problem.noScreens")
        case .spacesUnavailable:
            return L("problem.spacesUnavailable")
        case let .appNotInstalled(name):
            return L("problem.appNotInstalled", name)
        case let .appNotRunning(name):
            return L("problem.appNotRunning", name)
        case let .screenMissing(name):
            return L("problem.screenMissing", name)
        case .desktopCreationFailed:
            return L("problem.desktopCreation")
        case let .desktopAssignmentFailed(name):
            return L("problem.desktopAssignment", name)
        case let .desktopActivationFailed(name):
            return L("problem.desktopActivation", name)
        case let .windowNotFound(name):
            return L("problem.windowNotFound", name)
        }
    }
}
