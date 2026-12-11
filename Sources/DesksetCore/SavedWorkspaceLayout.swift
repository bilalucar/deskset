import Foundation

public struct SavedApplicationLayout: Codable, Equatable, Sendable {
    public let bundleIdentifier: String
    public let applicationName: String
    public let screenIndex: Int
    public let displayIdentifier: String
    public let spaceIndex: Int
    public let frame: NormalizedRect
    /// When false the app is arranged only if it is already running; applying
    /// the layout never opens it.
    public var launchIfNeeded: Bool

    public init(
        bundleIdentifier: String,
        applicationName: String,
        screenIndex: Int,
        displayIdentifier: String,
        spaceIndex: Int,
        frame: NormalizedRect,
        launchIfNeeded: Bool = true
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.applicationName = applicationName
        self.screenIndex = screenIndex
        self.displayIdentifier = displayIdentifier
        self.spaceIndex = spaceIndex
        self.frame = frame
        self.launchIfNeeded = launchIfNeeded
    }

    private enum CodingKeys: String, CodingKey {
        case bundleIdentifier, applicationName, screenIndex, displayIdentifier, spaceIndex, frame
        case launchIfNeeded
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        bundleIdentifier = try container.decode(String.self, forKey: .bundleIdentifier)
        applicationName = try container.decode(String.self, forKey: .applicationName)
        screenIndex = try container.decode(Int.self, forKey: .screenIndex)
        displayIdentifier = try container.decode(String.self, forKey: .displayIdentifier)
        spaceIndex = try container.decode(Int.self, forKey: .spaceIndex)
        frame = try container.decode(NormalizedRect.self, forKey: .frame)
        // Layouts saved before this option existed always launched their apps.
        launchIfNeeded = try container.decodeIfPresent(Bool.self, forKey: .launchIfNeeded) ?? true
    }
}

public struct SavedActiveSpace: Codable, Equatable, Sendable {
    public let screenIndex: Int
    public let displayIdentifier: String
    public let spaceIndex: Int

    public init(screenIndex: Int, displayIdentifier: String, spaceIndex: Int) {
        self.screenIndex = screenIndex
        self.displayIdentifier = displayIdentifier
        self.spaceIndex = spaceIndex
    }
}

public struct SavedWorkspaceLayout: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var updatedAt: Date
    public var applications: [SavedApplicationLayout]
    public var activeSpaces: [SavedActiveSpace]
    public var shortcut: KeyCombo?
    /// Every display connected when the layout was saved, left to right.
    /// Empty for layouts saved by older builds.
    public var displays: [SavedDisplay]

    public init(
        id: UUID = UUID(),
        name: String,
        updatedAt: Date = Date(),
        applications: [SavedApplicationLayout],
        activeSpaces: [SavedActiveSpace],
        shortcut: KeyCombo? = nil,
        displays: [SavedDisplay] = []
    ) {
        self.id = id
        self.name = name
        self.updatedAt = updatedAt
        self.applications = applications
        self.activeSpaces = activeSpaces
        self.shortcut = shortcut
        self.displays = displays
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, updatedAt, applications, activeSpaces, shortcut, displays
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        applications = try container.decodeIfPresent(
            [SavedApplicationLayout].self,
            forKey: .applications
        ) ?? []
        activeSpaces = try container.decodeIfPresent(
            [SavedActiveSpace].self,
            forKey: .activeSpaces
        ) ?? []
        shortcut = try container.decodeIfPresent(KeyCombo.self, forKey: .shortcut)
        displays = try container.decodeIfPresent([SavedDisplay].self, forKey: .displays) ?? []
    }

    /// Keep the capture's display configuration and the selected apps' geometry.
    public func includingApplications(_ bundleIdentifiers: Set<String>) -> SavedWorkspaceLayout {
        var layout = self
        layout.applications = applications.filter { bundleIdentifiers.contains($0.bundleIdentifier) }
        return layout
    }

    /// This layout with its windows replaced from `capture`: the `selected`
    /// apps take their captured position, and this layout's apps that aren't
    /// open in `capture` keep their saved one.
    public func replacingWindows(
        with capture: SavedWorkspaceLayout,
        selected bundleIdentifiers: Set<String>
    ) -> SavedWorkspaceLayout {
        let captured = Set(capture.applications.map(\.bundleIdentifier))
        var layout = self
        layout.applications = capture.includingApplications(bundleIdentifiers).applications
            + applications.filter { !captured.contains($0.bundleIdentifier) }
        layout.activeSpaces = capture.activeSpaces
        layout.displays = capture.displays
        return layout
    }

    /// Number of distinct displays the layout touches.
    public var screenCount: Int {
        Set(applications.map(\.screenIndex)).count
    }

    /// Highest desktop (Space) count needed on any display.
    public var requiredDesktopCount: Int {
        (applications.map(\.spaceIndex).max() ?? -1) + 1
    }

    /// Applications grouped by display, then desktop, in a stable order for UI.
    public var groups: [LayoutGroup] {
        let grouped = Dictionary(grouping: applications) {
            LayoutGroup.Key(screenIndex: $0.screenIndex, spaceIndex: $0.spaceIndex)
        }
        return grouped.keys.sorted().map { key in
            LayoutGroup(
                key: key,
                applications: (grouped[key] ?? []).sorted {
                    if $0.frame.x != $1.frame.x { return $0.frame.x < $1.frame.x }
                    return $0.applicationName.localizedStandardCompare(
                        $1.applicationName
                    ) == .orderedAscending
                }
            )
        }
    }
}

public struct LayoutGroup: Equatable, Sendable, Identifiable {
    public struct Key: Hashable, Comparable, Sendable {
        public let screenIndex: Int
        public let spaceIndex: Int

        public init(screenIndex: Int, spaceIndex: Int) {
            self.screenIndex = screenIndex
            self.spaceIndex = spaceIndex
        }

        public static func < (lhs: Key, rhs: Key) -> Bool {
            lhs.screenIndex == rhs.screenIndex
                ? lhs.spaceIndex < rhs.spaceIndex
                : lhs.screenIndex < rhs.screenIndex
        }
    }

    public let key: Key
    public let applications: [SavedApplicationLayout]

    public var id: Key { key }
}

public struct SavedLayoutLibrary: Codable, Equatable, Sendable {
    public var selectedLayoutID: UUID?
    public var layouts: [SavedWorkspaceLayout]

    public init(selectedLayoutID: UUID? = nil, layouts: [SavedWorkspaceLayout] = []) {
        self.selectedLayoutID = selectedLayoutID
        self.layouts = layouts
    }
}
