import Foundation

/// The settings panes listed under "Settings" in the main window's sidebar,
/// in sidebar order.
public enum SettingsSection: String, CaseIterable, Sendable {
    case general
    case displays
    case data
    case permissions
    case updates
    case about

    /// SF Symbol drawn in white on the pane's coloured tile.
    public var symbolName: String {
        switch self {
        case .general: "gearshape.fill"
        case .displays: "display"
        case .data: "externaldrive.fill"
        case .permissions: "hand.raised.fill"
        case .updates: "arrow.down.circle.fill"
        case .about: "info.circle.fill"
        }
    }

    /// Words a search also finds the pane by, besides its localized title.
    /// Both languages are listed so a search works whatever the UI language
    /// is, and so the matching can be tested without localized strings.
    public var searchKeywords: [String] {
        switch self {
        case .general:
            ["general", "login", "startup", "automation", "url", "shortcuts", "raycast", "alfred",
             "genel", "giriş", "açılış", "otomasyon", "kestirmeler"]
        case .displays:
            ["displays", "monitor", "screen", "shortcut", "automatic", "auto apply",
             "ekranlar", "monitör", "kısayol", "otomatik"]
        case .data:
            ["data", "backup", "restore", "import", "export", "diagnostics", "support", "file",
             "veri", "yedek", "geri yükle", "içe aktar", "dışa aktar", "tanılama", "destek", "dosya"]
        case .permissions:
            ["permissions", "accessibility", "privacy", "mission control", "spaces", "desktops",
             "izinler", "erişilebilirlik", "gizlilik", "masaüstü"]
        case .updates:
            ["updates", "version", "sparkle", "güncellemeler", "sürüm"]
        case .about:
            ["about", "version", "website", "donate", "coffee", "hakkında", "sürüm", "web sitesi", "bağış", "kahve"]
        }
    }
}

/// What the main window's sidebar can select: a saved layout or a settings
/// pane.
public enum SidebarDestination: Hashable, Sendable {
    case layout(UUID)
    case settings(SettingsSection)

    public var layoutID: UUID? {
        if case let .layout(id) = self { return id }
        return nil
    }

    public var settingsSection: SettingsSection? {
        if case let .settings(section) = self { return section }
        return nil
    }

    /// Stable text form kept in user defaults to reopen the window where
    /// it was left: `layout:<UUID>` or `settings:<pane>`.
    public var storageValue: String {
        switch self {
        case let .layout(id): "layout:\(id.uuidString)"
        case let .settings(section): "settings:\(section.rawValue)"
        }
    }

    public init?(storageValue: String?) {
        guard let storageValue,
              let colon = storageValue.firstIndex(of: ":")
        else { return nil }
        let kind = storageValue[..<colon]
        let value = String(storageValue[storageValue.index(after: colon)...])
        switch kind {
        case "layout":
            guard let id = UUID(uuidString: value) else { return nil }
            self = .layout(id)
        case "settings":
            guard let section = SettingsSection(rawValue: value) else { return nil }
            self = .settings(section)
        default:
            return nil
        }
    }
}

/// Why the main window is being shown; decides what the sidebar selects.
public enum MainWindowRoute: Equatable, Sendable {
    /// Reopening the app from Finder or the Dock: keep what was shown last.
    case restore
    /// "Manage Layouts…", `deskset://open`, saving a layout: the selected
    /// layout.
    case layouts
    /// One specific layout.
    case layout(UUID)
    /// The layout at a position in the sidebar (debug snapshots).
    case layoutAt(Int)
    /// "Settings…", ⌘, and `deskset://settings`: the General pane.
    case settings
    /// One specific settings pane (`deskset://about` opens `.about`).
    case section(SettingsSection)

    /// Maps the host of a `deskset://` URL to a route. Hosts that don't
    /// open the window (`apply`, `undo`…) return `nil`.
    public init?(urlHost: String?) {
        switch urlHost {
        case nil, "open": self = .layouts
        case "settings": self = .settings
        case "about": self = .section(.about)
        default: return nil
        }
    }

    /// Reads `-debugSelect general|displays|data|permissions|updates|about|layout:<index>`.
    /// Unknown or empty values return `nil`.
    public init?(debugArgument: String?) {
        guard let argument = debugArgument?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
            !argument.isEmpty
        else { return nil }
        if argument.hasPrefix("layout:") {
            guard let index = Int(argument.dropFirst("layout:".count)), index >= 0 else { return nil }
            self = .layoutAt(index)
        } else if let section = SettingsSection(rawValue: argument) {
            self = .section(section)
        } else {
            return nil
        }
    }
}

/// Decides what the main window's sidebar selects.
public enum SidebarSelection {
    /// Where a route lands.
    /// - Parameters:
    ///   - current: what the open window shows, or the selection remembered
    ///     from the last launch when the window is being created.
    ///   - selectedLayoutID: the layout the store marks as selected.
    ///   - layoutIDs: saved layouts in sidebar order.
    public static func resolve(
        _ route: MainWindowRoute,
        current: SidebarDestination?,
        selectedLayoutID: UUID?,
        layoutIDs: [UUID]
    ) -> SidebarDestination {
        switch route {
        case .restore:
            return validated(current, selectedLayoutID: selectedLayoutID, layoutIDs: layoutIDs)
        case .layouts:
            return defaultDestination(selectedLayoutID: selectedLayoutID, layoutIDs: layoutIDs)
        case let .layout(id):
            return validated(.layout(id), selectedLayoutID: selectedLayoutID, layoutIDs: layoutIDs)
        case let .layoutAt(index):
            guard layoutIDs.indices.contains(index) else {
                return defaultDestination(selectedLayoutID: selectedLayoutID, layoutIDs: layoutIDs)
            }
            return .layout(layoutIDs[index])
        case .settings:
            return .settings(.general)
        case let .section(section):
            return .settings(section)
        }
    }

    /// Keeps `destination` when it still exists; a deleted layout falls back
    /// to the default.
    public static func validated(
        _ destination: SidebarDestination?,
        selectedLayoutID: UUID?,
        layoutIDs: [UUID]
    ) -> SidebarDestination {
        switch destination {
        case let .layout(id) where layoutIDs.contains(id):
            return .layout(id)
        case let .settings(section):
            return .settings(section)
        case .layout, nil:
            return defaultDestination(selectedLayoutID: selectedLayoutID, layoutIDs: layoutIDs)
        }
    }

    /// The selected layout, else the first one, else General when nothing
    /// is saved yet.
    public static func defaultDestination(selectedLayoutID: UUID?, layoutIDs: [UUID]) -> SidebarDestination {
        if let selectedLayoutID, layoutIDs.contains(selectedLayoutID) {
            return .layout(selectedLayoutID)
        }
        if let first = layoutIDs.first {
            return .layout(first)
        }
        return .settings(.general)
    }
}

/// Filters the sidebar by the search field. Matching ignores case and
/// accents and treats Turkish "ı/İ" like "i", so "iletisim" finds
/// "İletişim". Every word typed must appear in one of the item's texts.
public enum SidebarSearch {
    /// Lowercased, accent-free form used for comparison.
    public static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ı", with: "i")
    }

    /// Whether every word of `query` is found in at least one of `fields`.
    /// An empty query matches everything.
    public static func matches(_ query: String, fields: [String]) -> Bool {
        let words = normalize(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = fields.map(normalize)
        return words.allSatisfy { word in
            haystack.contains { $0.contains(word) }
        }
    }

    /// Layouts whose name or app names match, in their sidebar order.
    public static func layouts(
        _ layouts: [SavedWorkspaceLayout],
        matching query: String
    ) -> [SavedWorkspaceLayout] {
        layouts.filter { layout in
            matches(query, fields: [layout.name] + layout.applications.map(\.applicationName))
        }
    }

    /// Settings panes whose localized title or keywords match, in sidebar
    /// order.
    public static func sections(
        matching query: String,
        title: (SettingsSection) -> String
    ) -> [SettingsSection] {
        SettingsSection.allCases.filter { section in
            matches(query, fields: [title(section)] + section.searchKeywords)
        }
    }
}
