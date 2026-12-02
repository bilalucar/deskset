import Foundation
import OSLog
import ServiceManagement

/// Launch-at-login via the modern Service Management API (macOS 13+).
enum LoginItem {
    private static let logger = Logger(subsystem: AppInfo.bundleIdentifier, category: "login-item")

    /// Registered, including when macOS still awaits user approval.
    static var isEnabled: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    static var requiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            logger.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
