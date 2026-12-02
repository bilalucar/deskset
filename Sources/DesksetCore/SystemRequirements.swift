import Foundation

/// Mission Control settings Deskset depends on to address desktops reliably.
public enum SystemRequirement: String, CaseIterable, Sendable {
    /// "Displays have separate Spaces" must be on (com.apple.spaces spans-displays = false).
    case separateSpacesPerDisplay
    /// "Automatically rearrange Spaces based on most recent use" must be off (com.apple.dock mru-spaces = false).
    case fixedSpaceOrder
}

public enum SystemRequirementCheck {
    /// Evaluates raw preference values. `nil` means the key is absent, which
    /// is the macOS default: separate Spaces on, MRU rearranging on.
    public static func unmet(
        spansDisplays: Bool?,
        mruSpaces: Bool?
    ) -> [SystemRequirement] {
        var result: [SystemRequirement] = []
        if spansDisplays == true {
            result.append(.separateSpacesPerDisplay)
        }
        if mruSpaces ?? true {
            result.append(.fixedSpaceOrder)
        }
        return result
    }
}
