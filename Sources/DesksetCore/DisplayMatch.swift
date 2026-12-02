import Foundation

/// A display that was connected when a layout was saved, left to right.
///
/// Only `identifier` and `isBuiltIn` take part in matching layouts to the
/// connected displays; `name` and the size are for showing the layout.
public struct SavedDisplay: Codable, Equatable, Sendable {
    /// Display UUID. Can change when the same monitor moves to another port,
    /// so it only ranks layouts; it never decides whether one may be applied.
    public let identifier: String
    public let isBuiltIn: Bool
    /// The monitor's name as macOS shows it ("Built-in Retina Display",
    /// "LG UltraFine"). Nil for layouts saved by older builds.
    public let name: String?
    /// Size in points of the area windows are positioned in (the screen
    /// minus menu bar and Dock), the area `NormalizedRect` is relative to.
    /// Nil for layouts saved by older builds.
    public let visibleWidth: Double?
    public let visibleHeight: Double?

    public init(
        identifier: String,
        isBuiltIn: Bool,
        name: String? = nil,
        visibleWidth: Double? = nil,
        visibleHeight: Double? = nil
    ) {
        self.identifier = identifier
        self.isBuiltIn = isBuiltIn
        self.name = name
        self.visibleWidth = visibleWidth
        self.visibleHeight = visibleHeight
    }

    private enum CodingKeys: String, CodingKey {
        case identifier, isBuiltIn, name, visibleWidth, visibleHeight
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        identifier = try container.decode(String.self, forKey: .identifier)
        isBuiltIn = try container.decode(Bool.self, forKey: .isBuiltIn)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        visibleWidth = try container.decodeIfPresent(Double.self, forKey: .visibleWidth)
        visibleHeight = try container.decodeIfPresent(Double.self, forKey: .visibleHeight)
    }

    /// Width divided by height, when the size was recorded and makes sense.
    public var aspectRatio: Double? {
        guard let visibleWidth, let visibleHeight,
              visibleWidth.isFinite, visibleHeight.isFinite,
              visibleWidth > 0, visibleHeight > 0
        else { return nil }
        return visibleWidth / visibleHeight
    }
}

/// A display connected right now, left to right.
public struct ConnectedDisplay: Equatable, Sendable {
    public let identifier: String
    public let isBuiltIn: Bool
    public let isMain: Bool

    public init(identifier: String, isBuiltIn: Bool, isMain: Bool) {
        self.identifier = identifier
        self.isBuiltIn = isBuiltIn
        self.isMain = isMain
    }
}

/// How well a layout fits the displays that are connected now.
public enum DisplayMatch: Equatable, Sendable {
    /// The very same displays are connected.
    case exact
    /// Same number of displays, with the built-in one in the same place.
    case sameArrangement
    /// Same number of displays, arranged differently.
    case sameCount
    /// Saved before displays were recorded; enough displays are connected.
    case enoughDisplays
    /// The layout needs a different number of displays.
    case mismatch(required: Int, connected: Int)

    public var isApplicable: Bool {
        if case .mismatch = self { return false }
        return true
    }

    /// Higher is a better fit; used to pick a layout for the current setup.
    var rank: Int {
        switch self {
        case .exact: return 4
        case .sameArrangement: return 3
        case .sameCount: return 2
        case .enoughDisplays: return 1
        case .mismatch: return 0
        }
    }
}

extension SavedWorkspaceLayout {
    /// Displays the layout needs. Layouts saved before displays were recorded
    /// only know the displays their windows were on.
    public var requiredDisplayCount: Int {
        if !displays.isEmpty {
            return displays.count
        }
        let indices = applications.map(\.screenIndex) + activeSpaces.map(\.screenIndex)
        return (indices.max() ?? -1) + 1
    }

    public func displayMatch(for connected: [ConnectedDisplay]) -> DisplayMatch {
        guard !displays.isEmpty else {
            return connected.count >= requiredDisplayCount
                ? .enoughDisplays
                : .mismatch(required: requiredDisplayCount, connected: connected.count)
        }
        guard displays.count == connected.count else {
            return .mismatch(required: displays.count, connected: connected.count)
        }
        if Set(displays.map(\.identifier)) == Set(connected.map(\.identifier)) {
            return .exact
        }
        if displays.map(\.isBuiltIn) == connected.map(\.isBuiltIn) {
            return .sameArrangement
        }
        return .sameCount
    }

    /// The layout that best fits `connected`; ties go to the one listed first.
    public static func bestMatch(
        in layouts: [SavedWorkspaceLayout],
        for connected: [ConnectedDisplay]
    ) -> SavedWorkspaceLayout? {
        var best: (layout: SavedWorkspaceLayout, rank: Int)?
        for layout in layouts {
            let rank = layout.displayMatch(for: connected).rank
            if rank > 0, rank > (best?.rank ?? 0) {
                best = (layout, rank)
            }
        }
        return best?.layout
    }
}
