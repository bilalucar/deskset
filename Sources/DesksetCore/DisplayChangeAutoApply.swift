import Foundation

/// Which displays are connected, ignoring their order, resolution and which
/// one is main. Two setups with the same signature are the same desk.
public struct DisplaySignature: Hashable, Sendable {
    public let identifiers: [String]

    public init(_ displays: [ConnectedDisplay]) {
        identifiers = displays.map(\.identifier).sorted()
    }
}

/// The last layout applied because the displays changed.
public struct AutoApplyRecord: Equatable, Sendable {
    public let signature: DisplaySignature
    public let layoutID: UUID
    public let date: Date

    public init(signature: DisplaySignature, layoutID: UUID, date: Date) {
        self.signature = signature
        self.layoutID = layoutID
        self.date = date
    }
}

/// Decides whether to apply the matching layout after macOS reports a
/// display change (docking or undocking a laptop). The app schedules the
/// check; this type only decides, so every rule is testable.
public enum DisplayChangeAutoApply {
    /// macOS sends several notifications while monitors wake up; the
    /// displays must be unchanged for this long before acting.
    public static let settleDelay: TimeInterval = 2
    /// The same layout isn't applied again for the same displays within
    /// this time, so a flickering cable can't rearrange windows repeatedly.
    public static let cooldown: TimeInterval = 60

    public struct Input: Sendable {
        public var isEnabled: Bool
        /// Displays when the last check ran; `nil` right after launch.
        public var previousDisplays: [ConnectedDisplay]?
        public var currentDisplays: [ConnectedDisplay]
        /// Best matching layout for `currentDisplays`, if any.
        public var matchingLayoutID: UUID?
        public var lastAutoApply: AutoApplyRecord?
        /// When macOS last reported a display change.
        public var lastDisplayChange: Date
        public var now: Date
        public var isApplying: Bool
        public var isTrusted: Bool

        public init(
            isEnabled: Bool,
            previousDisplays: [ConnectedDisplay]?,
            currentDisplays: [ConnectedDisplay],
            matchingLayoutID: UUID?,
            lastAutoApply: AutoApplyRecord?,
            lastDisplayChange: Date,
            now: Date,
            isApplying: Bool,
            isTrusted: Bool
        ) {
            self.isEnabled = isEnabled
            self.previousDisplays = previousDisplays
            self.currentDisplays = currentDisplays
            self.matchingLayoutID = matchingLayoutID
            self.lastAutoApply = lastAutoApply
            self.lastDisplayChange = lastDisplayChange
            self.now = now
            self.isApplying = isApplying
            self.isTrusted = isTrusted
        }
    }

    public enum SkipReason: Equatable, Sendable {
        case disabled
        /// First check after launch; there is nothing to compare with.
        case noPreviousDisplays
        /// Only resolution, arrangement or main display changed.
        case displaysUnchanged
        /// Displays changed too recently; check again after `remaining`.
        case notSettled(remaining: TimeInterval)
        /// No display is reported, e.g. while all of them sleep.
        case noDisplays
        case applying
        case untrusted
        case noMatchingLayout
        case cooldown
    }

    public enum Decision: Equatable, Sendable {
        case apply(layoutID: UUID)
        case skip(SkipReason)

        /// Whether the current displays should become the baseline for the
        /// next change. Not while waiting to settle, while another layout is
        /// being applied (checked again later), or while no display shows.
        public var acceptsCurrentDisplays: Bool {
            switch self {
            case .apply: return true
            case .skip(.notSettled), .skip(.applying), .skip(.noDisplays): return false
            case .skip: return true
            }
        }
    }

    public static func decide(_ input: Input) -> Decision {
        guard input.isEnabled else { return .skip(.disabled) }

        let settledFor = input.now.timeIntervalSince(input.lastDisplayChange)
        if settledFor < settleDelay {
            return .skip(.notSettled(remaining: settleDelay - settledFor))
        }

        guard !input.currentDisplays.isEmpty else { return .skip(.noDisplays) }
        guard let previous = input.previousDisplays else { return .skip(.noPreviousDisplays) }
        let signature = DisplaySignature(input.currentDisplays)
        guard signature != DisplaySignature(previous) else { return .skip(.displaysUnchanged) }

        guard !input.isApplying else { return .skip(.applying) }
        guard input.isTrusted else { return .skip(.untrusted) }
        guard let layoutID = input.matchingLayoutID else { return .skip(.noMatchingLayout) }

        if let last = input.lastAutoApply,
           last.signature == signature,
           last.layoutID == layoutID,
           input.now.timeIntervalSince(last.date) < cooldown {
            return .skip(.cooldown)
        }
        return .apply(layoutID: layoutID)
    }
}
