import Foundation

public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome
    case accessibility
    case missionControl
    case firstLayout
    case done
}

/// Decides which onboarding steps to show; steps whose requirement is
/// already satisfied are skipped automatically.
public struct OnboardingFlow: Sendable {
    public private(set) var step: OnboardingStep = .welcome

    public init() {}

    public mutating func advance(
        isTrusted: Bool,
        unmetRequirements: [SystemRequirement],
        hasLayouts: Bool
    ) {
        var next = OnboardingStep(rawValue: step.rawValue + 1) ?? .done
        while next != .done && Self.canSkip(
            next,
            isTrusted: isTrusted,
            unmetRequirements: unmetRequirements,
            hasLayouts: hasLayouts
        ) {
            next = OnboardingStep(rawValue: next.rawValue + 1) ?? .done
        }
        step = next
    }

    public mutating func goBack(
        isTrusted: Bool,
        unmetRequirements: [SystemRequirement],
        hasLayouts: Bool
    ) {
        var previous = OnboardingStep(rawValue: max(0, step.rawValue - 1)) ?? .welcome
        while previous != .welcome && Self.canSkip(
            previous,
            isTrusted: isTrusted,
            unmetRequirements: unmetRequirements,
            hasLayouts: hasLayouts
        ) {
            previous = OnboardingStep(rawValue: previous.rawValue - 1) ?? .welcome
        }
        step = previous
    }

    static func canSkip(
        _ step: OnboardingStep,
        isTrusted: Bool,
        unmetRequirements: [SystemRequirement],
        hasLayouts: Bool
    ) -> Bool {
        switch step {
        case .welcome, .done:
            return false
        case .accessibility:
            return isTrusted
        case .missionControl:
            return unmetRequirements.isEmpty
        case .firstLayout:
            return hasLayouts
        }
    }
}
