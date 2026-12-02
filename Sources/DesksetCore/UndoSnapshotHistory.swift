import Foundation

/// The windows as they were right before a layout was applied. Lives in
/// memory only; it is never saved to the layout library.
public struct UndoSnapshot: Equatable, Sendable {
    /// The captured arrangement, applied as-is to undo.
    public let layout: SavedWorkspaceLayout
    /// Name of the layout whose apply this snapshot undoes.
    public let appliedLayoutName: String
    public let takenAt: Date

    public init(layout: SavedWorkspaceLayout, appliedLayoutName: String, takenAt: Date) {
        self.layout = layout
        self.appliedLayoutName = appliedLayoutName
        self.takenAt = takenAt
    }
}

/// Whether "Undo" can run right now, and why not.
public enum UndoAvailability: Equatable, Sendable {
    /// Undo would restore the windows from before `layoutName` was applied.
    case available(layoutName: String)
    case nothingToUndo
    case expired
    /// The displays connected now aren't the ones the snapshot was taken on.
    case displaysChanged(layoutName: String)

    public var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    /// The applied layout the snapshot belongs to, while one is kept.
    public var layoutName: String? {
        switch self {
        case let .available(name), let .displaysChanged(name): return name
        case .nothingToUndo, .expired: return nil
        }
    }
}

/// Keeps the single most recent "before apply" snapshot and decides when it
/// may be used. Undo consumes the snapshot, so undoing never creates a new
/// undo point and two undos can't ping-pong between arrangements.
public struct UndoSnapshotHistory: Equatable, Sendable {
    public static let defaultLifetime: TimeInterval = 30 * 60

    /// How long a snapshot stays usable; older ones describe windows the
    /// user has likely rearranged by hand since.
    public let lifetime: TimeInterval
    public private(set) var snapshot: UndoSnapshot?

    public init(lifetime: TimeInterval = Self.defaultLifetime) {
        self.lifetime = lifetime
    }

    /// Replaces any earlier snapshot. A capture without apps can't restore
    /// anything, and keeping the older snapshot would undo two applies at
    /// once, so it leaves no undo point at all.
    public mutating func record(
        _ capture: SavedWorkspaceLayout,
        beforeApplying layoutName: String,
        at date: Date = Date()
    ) {
        guard !capture.applications.isEmpty else {
            snapshot = nil
            return
        }
        // Undo puts back what was on screen; an app the user has quit since
        // stays closed instead of being launched again.
        var layout = capture
        for index in layout.applications.indices {
            layout.applications[index].launchIfNeeded = false
        }
        snapshot = UndoSnapshot(layout: layout, appliedLayoutName: layoutName, takenAt: date)
    }

    public func availability(
        for connected: [ConnectedDisplay],
        at date: Date = Date()
    ) -> UndoAvailability {
        guard let snapshot else { return .nothingToUndo }
        guard date.timeIntervalSince(snapshot.takenAt) < lifetime else { return .expired }
        // Positions are relative to specific screens; on other displays the
        // "previous arrangement" doesn't exist.
        guard !snapshot.layout.displays.isEmpty,
              snapshot.layout.displayMatch(for: connected) == .exact
        else {
            return .displaysChanged(layoutName: snapshot.appliedLayoutName)
        }
        return .available(layoutName: snapshot.appliedLayoutName)
    }

    /// Returns the layout to apply for undo and forgets it. Expired
    /// snapshots are dropped; one refused for other displays is kept, in case
    /// the original displays come back before it expires.
    public mutating func takeForUndo(
        for connected: [ConnectedDisplay],
        at date: Date = Date()
    ) -> SavedWorkspaceLayout? {
        switch availability(for: connected, at: date) {
        case .available:
            defer { snapshot = nil }
            return snapshot?.layout
        case .expired:
            snapshot = nil
            return nil
        case .nothingToUndo, .displaysChanged:
            return nil
        }
    }

    public mutating func clear() {
        snapshot = nil
    }
}
