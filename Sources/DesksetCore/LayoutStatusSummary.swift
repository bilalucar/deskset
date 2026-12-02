import Foundation

/// What the manager shows about a layout in its sidebar row and detail
/// header, decided from its contents and how it fits the connected displays.
/// The app turns this into localized text; keeping the decision here makes
/// it testable.
public struct LayoutStatusSummary: Equatable, Sendable {
    /// The second line of a sidebar row.
    public enum Subtitle: Equatable, Sendable {
        /// "6 apps · 3 displays"
        case contents(applications: Int, displays: Int)
        /// "Needs 3 displays"
        case needsDisplays(required: Int)
    }

    /// Shown above the detail when the layout can't be applied:
    /// "Needs 3 displays — 1 connected".
    public struct MismatchCallout: Equatable, Sendable {
        public let requiredDisplays: Int
        public let connectedDisplays: Int
    }

    public let subtitle: Subtitle
    /// Whether the layout can be applied with the displays connected now.
    /// Rows that can't are drawn secondary.
    public let fitsDisplays: Bool
    /// Displays the layout uses, at least 1 (a layout always uses a display,
    /// even a legacy one that recorded none).
    public let displayCount: Int
    public let callout: MismatchCallout?

    public init(applicationCount: Int, requiredDisplayCount: Int, match: DisplayMatch) {
        let displays = max(requiredDisplayCount, 1)
        let applications = max(applicationCount, 0)
        displayCount = displays
        switch match {
        case let .mismatch(required, connected):
            let required = max(required, 1)
            let connected = max(connected, 0)
            fitsDisplays = false
            subtitle = .needsDisplays(required: required)
            callout = MismatchCallout(requiredDisplays: required, connectedDisplays: connected)
        case .exact, .sameArrangement, .sameCount, .enoughDisplays:
            fitsDisplays = true
            subtitle = .contents(applications: applications, displays: displays)
            callout = nil
        }
    }

    public init(layout: SavedWorkspaceLayout, connected: [ConnectedDisplay]) {
        self.init(
            applicationCount: layout.applications.count,
            requiredDisplayCount: layout.requiredDisplayCount,
            match: layout.displayMatch(for: connected)
        )
    }
}

/// "2 weeks ago" for a layout's last update.
public enum RelativeUpdateDate {
    /// Changes younger than this read as "just now" instead of "in 0 seconds".
    public static let justNowInterval: TimeInterval = 60

    /// `nil` means "just now": the date is under a minute old, or in the
    /// future (the clock moved back since the layout was saved).
    public static func description(
        for date: Date,
        relativeTo now: Date,
        locale: Locale = .current
    ) -> String? {
        guard now.timeIntervalSince(date) >= justNowInterval else {
            return nil
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .numeric
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
