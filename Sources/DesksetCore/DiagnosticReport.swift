import Foundation

/// Everything the "Copy diagnostic info" report needs, gathered by the app.
public struct DiagnosticInfo: Equatable, Sendable {
    public struct Display: Equatable, Sendable {
        /// Used only to work out which layouts fit the current displays;
        /// never written into the report.
        public var identifier: String
        public var width: Int
        public var height: Int
        public var scale: Double
        public var isBuiltIn: Bool
        public var isMain: Bool

        public init(
            identifier: String,
            width: Int,
            height: Int,
            scale: Double,
            isBuiltIn: Bool,
            isMain: Bool
        ) {
            self.identifier = identifier
            self.width = width
            self.height = height
            self.scale = scale
            self.isBuiltIn = isBuiltIn
            self.isMain = isMain
        }
    }

    public var generatedAt: Date
    public var appVersion: String
    public var appBuild: String
    public var macOSVersion: String
    public var architecture: String
    public var accessibilityTrusted: Bool
    public var unmetRequirements: [SystemRequirement]
    public var privateSpacesAPIAvailable: Bool
    /// Left to right.
    public var displays: [Display]
    public var layouts: [SavedWorkspaceLayout]
    public var backupCount: Int

    public init(
        generatedAt: Date,
        appVersion: String,
        appBuild: String,
        macOSVersion: String,
        architecture: String,
        accessibilityTrusted: Bool,
        unmetRequirements: [SystemRequirement],
        privateSpacesAPIAvailable: Bool,
        displays: [Display],
        layouts: [SavedWorkspaceLayout],
        backupCount: Int
    ) {
        self.generatedAt = generatedAt
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.macOSVersion = macOSVersion
        self.architecture = architecture
        self.accessibilityTrusted = accessibilityTrusted
        self.unmetRequirements = unmetRequirements
        self.privateSpacesAPIAvailable = privateSpacesAPIAvailable
        self.displays = displays
        self.layouts = layouts
        self.backupCount = backupCount
    }
}

/// Plain-text report users paste into a support request. It is English on
/// purpose (support reads it) and leaves out anything personal: no layout
/// or app names, bundle identifiers, or display identifiers.
public enum DiagnosticReport {
    public static func make(_ info: DiagnosticInfo) -> String {
        var lines: [String] = []
        lines.append("Deskset diagnostic info")
        lines.append("Generated: \(timestamp(info.generatedAt))")
        lines.append("")
        lines.append("App: \(info.appVersion) (\(info.appBuild))")
        lines.append("macOS: \(info.macOSVersion)")
        lines.append("Architecture: \(info.architecture)")
        lines.append("Accessibility trusted: \(yesNo(info.accessibilityTrusted))")
        let unmet = info.unmetRequirements.map(\.rawValue).sorted()
        lines.append("Unmet Mission Control requirements: \(unmet.isEmpty ? "none" : unmet.joined(separator: ", "))")
        lines.append("Private Spaces API available: \(yesNo(info.privateSpacesAPIAvailable))")
        lines.append("")

        lines.append("Displays: \(info.displays.count)")
        for (index, display) in info.displays.enumerated() {
            var traits: [String] = []
            if display.isBuiltIn { traits.append("built-in") }
            if display.isMain { traits.append("main") }
            let suffix = traits.isEmpty ? "" : ", " + traits.joined(separator: ", ")
            lines.append("  \(index + 1). \(display.width)x\(display.height) pt @\(scale(display.scale))x\(suffix)")
        }
        lines.append("")

        let connected = info.displays.map {
            ConnectedDisplay(identifier: $0.identifier, isBuiltIn: $0.isBuiltIn, isMain: $0.isMain)
        }
        lines.append("Layouts: \(info.layouts.count)")
        for (index, layout) in info.layouts.enumerated() {
            let fields = [
                "apps \(layout.applications.count)",
                "displays \(layout.requiredDisplayCount)",
                "desktops \(layout.requiredDesktopCount)",
                "shortcut \(yesNo(layout.shortcut != nil))",
                "fits now \(describe(layout.displayMatch(for: connected)))"
            ]
            lines.append("  \(index + 1). " + fields.joined(separator: ", "))
        }
        lines.append("Backups: \(info.backupCount)")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func yesNo(_ value: Bool) -> String {
        value ? "yes" : "no"
    }

    private static func scale(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value)
    }

    private static func describe(_ match: DisplayMatch) -> String {
        switch match {
        case .exact: return "exact"
        case .sameArrangement: return "same arrangement"
        case .sameCount: return "same count"
        case .enoughDisplays: return "enough displays"
        case .mismatch: return "no"
        }
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }
}
