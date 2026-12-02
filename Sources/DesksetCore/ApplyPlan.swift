import Foundation

/// A display as seen at apply time, ordered left to right by the caller.
public struct DisplaySnapshot: Equatable, Sendable {
    /// Stable display UUID.
    public let identifier: String
    public let isMain: Bool
    /// Number of regular desktops, or nil when WindowServer didn't report the
    /// display. Unknown counts never trigger desktop creation.
    public let desktopCount: Int?

    public init(identifier: String, isMain: Bool, desktopCount: Int?) {
        self.identifier = identifier
        self.isMain = isMain
        self.desktopCount = desktopCount
    }

    /// Older builds saved the main display as "Main" rather than its UUID.
    public static let legacyMainIdentifier = "Main"

    public func matches(savedIdentifier: String) -> Bool {
        guard !savedIdentifier.isEmpty else { return false }
        return savedIdentifier == identifier
            || (isMain && savedIdentifier == Self.legacyMainIdentifier)
    }
}

/// A saved layout mapped onto the displays that are connected now. Every
/// screen index and display identifier in `layout` refers to a real display,
/// and every desktop index either exists already or is listed in
/// `desktopsToCreate`.
public struct ApplyPlan: Equatable, Sendable {
    public let layout: SavedWorkspaceLayout
    /// Screen index → desktop count that must exist before assigning apps.
    public let desktopsToCreate: [Int: Int]

    public static let maximumDesktops = 16

    /// - Parameter needsDesktop: whether an app may cause desktops to be
    ///   created (false for apps that aren't running, for example).
    public init(
        layout: SavedWorkspaceLayout,
        displays: [DisplaySnapshot],
        needsDesktop: (SavedApplicationLayout) -> Bool = { _ in true }
    ) {
        guard !displays.isEmpty else {
            self.layout = layout
            self.desktopsToCreate = [:]
            return
        }

        var required: [Int: Int] = [:]

        func resolve(
            displayIdentifier: String,
            screenIndex: Int,
            spaceIndex: Int,
            mayGrow: Bool
        ) -> (screen: Int, space: Int) {
            let match: (index: Int, mayCreateDesktops: Bool)
            if let exact = displays.firstIndex(where: {
                $0.matches(savedIdentifier: displayIdentifier)
            }) {
                match = (exact, true)
            } else if displays.indices.contains(screenIndex) {
                match = (screenIndex, true)
            } else {
                // Several saved screens collapse onto the last one; don't
                // grow its desktops for screens that aren't there.
                match = (displays.count - 1, false)
            }

            let display = displays[match.index]
            var space = max(0, spaceIndex)
            // Desktops that earlier apps will create count as existing.
            if let known = display.desktopCount, known > 0 {
                let count = max(known, required[match.index] ?? 0)
                if space >= count {
                    if mayGrow, match.mayCreateDesktops, space < Self.maximumDesktops {
                        required[match.index] = max(required[match.index] ?? 0, space + 1)
                    } else {
                        space = count - 1
                    }
                }
            } else {
                // Unknown desktops: the app can only go where we can see.
                space = 0
            }
            return (match.index, space)
        }

        var resolved = layout
        resolved.applications = layout.applications.map { saved in
            let target = resolve(
                displayIdentifier: saved.displayIdentifier,
                screenIndex: saved.screenIndex,
                spaceIndex: saved.spaceIndex,
                mayGrow: needsDesktop(saved)
            )
            return SavedApplicationLayout(
                bundleIdentifier: saved.bundleIdentifier,
                applicationName: saved.applicationName,
                screenIndex: target.screen,
                displayIdentifier: displays[target.screen].identifier,
                spaceIndex: target.space,
                frame: saved.frame,
                launchIfNeeded: saved.launchIfNeeded
            )
        }

        var seenActive = Set<Int>()
        resolved.activeSpaces = layout.activeSpaces.compactMap { active in
            let target = resolve(
                displayIdentifier: active.displayIdentifier,
                screenIndex: active.screenIndex,
                spaceIndex: active.spaceIndex,
                mayGrow: false
            )
            // One visible desktop per display; the first saved one wins.
            guard seenActive.insert(target.screen).inserted else { return nil }
            return SavedActiveSpace(
                screenIndex: target.screen,
                displayIdentifier: displays[target.screen].identifier,
                spaceIndex: target.space
            )
        }

        self.layout = resolved
        self.desktopsToCreate = required.filter { index, count in
            count > (displays[index].desktopCount ?? Int.max)
        }
    }
}

extension SavedWorkspaceLayout {
    /// The layout without apps that are set not to launch and aren't running
    /// now. Applying skips them silently: no launch, no desktop, no problem
    /// reported.
    public func skippingApplicationsNotToLaunch(
        isRunning: (_ bundleIdentifier: String) -> Bool
    ) -> SavedWorkspaceLayout {
        var result = self
        result.applications = applications.filter { saved in
            saved.launchIfNeeded || isRunning(saved.bundleIdentifier)
        }
        return result
    }
}
