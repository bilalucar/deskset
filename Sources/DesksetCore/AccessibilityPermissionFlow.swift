public enum AccessibilityPermissionAction: Equatable, Sendable {
    case ready
    case requestPermission
    case waitForPermission
    case applyLayout
}

public struct AccessibilityPermissionFlow: Sendable {
    private var permissionWasRequested = false
    private var layoutIsPending = false

    public init() {}

    public mutating func applicationStarted(
        isTrusted: Bool
    ) -> AccessibilityPermissionAction {
        guard !isTrusted else {
            return .ready
        }

        permissionWasRequested = true
        return .requestPermission
    }

    public mutating func layoutRequested(
        isTrusted: Bool
    ) -> AccessibilityPermissionAction {
        guard !isTrusted else {
            layoutIsPending = false
            return .applyLayout
        }

        layoutIsPending = true

        guard !permissionWasRequested else {
            return .waitForPermission
        }

        permissionWasRequested = true
        return .requestPermission
    }

    public mutating func trustChanged(
        isTrusted: Bool
    ) -> AccessibilityPermissionAction {
        guard isTrusted else {
            return .waitForPermission
        }

        permissionWasRequested = false

        if layoutIsPending {
            layoutIsPending = false
            return .applyLayout
        }

        return .ready
    }
}
