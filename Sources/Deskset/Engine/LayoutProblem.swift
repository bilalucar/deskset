import Foundation

/// Something that prevented part of a layout from being restored.
enum LayoutProblem: Hashable {
    case accessibilityNotGranted
    case noScreens
    case spacesUnavailable
    case desktopCreationFailed
    case appNotInstalled(String)
    case appNotRunning(String)
    case screenMissing(String)
    case desktopAssignmentFailed(String)
    case desktopActivationFailed(String)
    case windowNotFound(String)

    var sortKey: String {
        switch self {
        case .accessibilityNotGranted: return "0"
        case .noScreens: return "1"
        case .spacesUnavailable: return "2"
        case .desktopCreationFailed: return "2b"
        case let .appNotInstalled(name): return "3\(name)"
        case let .appNotRunning(name): return "4\(name)"
        case let .screenMissing(name): return "5\(name)"
        case let .desktopAssignmentFailed(name): return "6\(name)"
        case let .desktopActivationFailed(name): return "7\(name)"
        case let .windowNotFound(name): return "8\(name)"
        }
    }
}
