import AppKit
import ApplicationServices
import DesksetCore
import OSLog

/// Restores a saved layout: launches missing apps, moves each app to its
/// desktop, sizes its window, then brings back the desktops that were visible
/// when the layout was saved.
final class LayoutApplier {
    private let accessibility = AccessibilityController()
    private let screenProvider = ScreenProvider()
    private let spaceController = SpaceController()
    private let logger = Logger(subsystem: AppInfo.bundleIdentifier, category: "apply")

    private(set) var isApplying = false

    func apply(
        _ layout: SavedWorkspaceLayout,
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        guard !isApplying else {
            logger.info("Ignoring apply request; one is already running")
            return
        }
        guard accessibility.isTrusted else {
            completion([.accessibilityNotGranted])
            return
        }

        let screens = screenProvider.screensFromLeftToRight()
        guard !screens.isEmpty else {
            completion([.noScreens])
            return
        }

        // Apps set not to open are left out entirely unless already running.
        let layout = layout.skippingApplicationsNotToLaunch { isRunning($0) }

        isApplying = true
        logger.info("Applying layout \(layout.name, privacy: .public) with \(layout.applications.count) apps on \(screens.count) screens")

        let finish: ([LayoutProblem]) -> Void = { [weak self] problems in
            self?.isApplying = false
            let unique = Array(Set(problems)).sorted { $0.sortKey < $1.sortKey }
            self?.logger.info("Finished with \(unique.count) problems: \(unique.map { String(describing: $0) }.joined(separator: "; "), privacy: .public)")
            completion(unique)
        }

        var problems: [LayoutProblem] = []
        if !spaceController.isSpacesAPIAvailable {
            problems.append(.spacesUnavailable)
        }

        let launched = launchApplications(for: layout.applications, problems: &problems)
        waitForWindows(of: launched, timeout: launched.isEmpty ? 0.3 : 10) { [weak self] in
            guard let self else { return }
            if self.spaceController.isSpacesAPIAvailable {
                let plan = self.makePlan(for: layout, screens: screens)
                self.createDesktops(
                    plan.desktopsToCreate.sorted { $0.key < $1.key },
                    index: 0,
                    screens: screens,
                    problems: problems
                ) { [weak self] problems in
                    self?.assignSavedApplications(
                        plan.layout.applications,
                        index: 0,
                        screens: screens,
                        problems: problems,
                        layout: plan.layout,
                        completion: finish
                    )
                }
            } else {
                // Without Spaces support, still place every window on its screen.
                finish(problems + self.placeWindowsInPlace(layout.applications, screens: screens))
            }
        }
    }

    // MARK: - Launching

    /// Opens apps that aren't running and asks running apps without a window
    /// to reopen one (like clicking their Dock icon). Returns the bundle
    /// identifiers to wait for.
    private func launchApplications(
        for applications: [SavedApplicationLayout],
        problems: inout [LayoutProblem]
    ) -> [String] {
        var launched: [String] = []
        var seen = Set<String>()

        for saved in applications where seen.insert(saved.bundleIdentifier).inserted {
            if let running = NSRunningApplication.runningApplications(
                withBundleIdentifier: saved.bundleIdentifier
            ).first {
                guard !AXWindows.hasContentWindow(for: running),
                      let appURL = running.bundleURL
                else {
                    continue
                }
                logger.info("\(saved.applicationName, privacy: .public) has no window; asking it to reopen one")
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = false
                NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
                launched.append(saved.bundleIdentifier)
                continue
            }
            guard let appURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: saved.bundleIdentifier
            ) else {
                problems.append(.appNotInstalled(saved.applicationName))
                continue
            }

            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.promptsUserIfNeeded = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            launched.append(saved.bundleIdentifier)
        }

        return launched
    }

    /// Polls until every launched app exposes a standard window, or the
    /// timeout passes, so slow-launching apps aren't reported as missing.
    private func waitForWindows(
        of bundleIdentifiers: [String],
        timeout: TimeInterval,
        completion: @escaping () -> Void
    ) {
        let deadline = Date().addingTimeInterval(timeout)

        func poll() {
            let pending = bundleIdentifiers.filter { identifier in
                guard let app = NSRunningApplication.runningApplications(
                    withBundleIdentifier: identifier
                ).first else {
                    return true
                }
                return !AXWindows.hasContentWindow(for: app)
            }

            if pending.isEmpty || Date() >= deadline {
                // A short settle delay lets freshly opened windows finish
                // their own initial positioning before we move them.
                DispatchQueue.main.asyncAfter(deadline: .now() + (bundleIdentifiers.isEmpty ? 0 : 0.6)) {
                    completion()
                }
                return
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: poll)
        }

        poll()
    }

    // MARK: - Planning

    /// Maps the layout onto the displays connected right now and decides,
    /// once, how many desktops each display needs.
    private func makePlan(
        for layout: SavedWorkspaceLayout,
        screens: [ScreenDescriptor]
    ) -> ApplyPlan {
        let displays = screens.map { screen in
            DisplaySnapshot(
                identifier: screen.displayIdentifier,
                isMain: screen.isMain,
                desktopCount: spaceController.userSpaceCount(on: screen)
            )
        }
        let plan = ApplyPlan(layout: layout, displays: displays) { [weak self] saved in
            self?.isRunning(saved.bundleIdentifier) ?? false
        }
        let counts = displays.map { $0.desktopCount.map(String.init) ?? "?" }.joined(separator: ",")
        logger.info("Desktops per display: \(counts, privacy: .public); to create: \(plan.desktopsToCreate.description, privacy: .public)")
        return plan
    }

    private func createDesktops(
        _ requests: [(key: Int, value: Int)],
        index: Int,
        screens: [ScreenDescriptor],
        problems: [LayoutProblem],
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        guard requests.indices.contains(index) else {
            completion(problems)
            return
        }

        let request = requests[index]
        let screen = screens[request.key]
        spaceController.ensureDesktopCount(request.value, on: screen) { [weak self] created in
            guard let self else { return }
            var problems = problems
            if !created {
                self.logger.error("Could not create desktops on screen \(request.key): \(self.spaceController.lastFailureDescription, privacy: .public)")
                problems.append(.desktopCreationFailed)
            }
            self.createDesktops(
                requests,
                index: index + 1,
                screens: screens,
                problems: problems,
                completion: completion
            )
        }
    }

    // MARK: - Desktop assignment

    private func assignSavedApplications(
        _ applications: [SavedApplicationLayout],
        index: Int,
        screens: [ScreenDescriptor],
        problems: [LayoutProblem],
        layout: SavedWorkspaceLayout,
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        guard applications.indices.contains(index) else {
            arrangeSavedGroups(
                layout: layout,
                screens: screens,
                problems: problems,
                completion: completion
            )
            return
        }

        let saved = applications[index]
        let next: ([LayoutProblem]) -> Void = { [weak self] nextProblems in
            self?.assignSavedApplications(
                applications,
                index: index + 1,
                screens: screens,
                problems: nextProblems,
                layout: layout,
                completion: completion
            )
        }

        // Apps without a window have nothing to move; placement reports them.
        guard let running = NSRunningApplication.runningApplications(
            withBundleIdentifier: saved.bundleIdentifier
        ).first, AXWindows.hasContentWindow(for: running) else {
            next(problems)
            return
        }
        guard let screen = resolvedScreen(for: saved, screens: screens) else {
            next(problems + [.screenMissing(saved.applicationName)])
            return
        }

        spaceController.assignApplication(
            bundleIdentifier: saved.bundleIdentifier,
            toSpaceAt: saved.spaceIndex,
            on: screen
        ) { [weak self] assigned in
            guard let self else { return }
            if !assigned {
                self.logger.error("Desktop assignment failed for \(saved.applicationName, privacy: .public): \(self.spaceController.lastFailureDescription, privacy: .public)")
            }
            next(assigned ? problems : problems + [.desktopAssignmentFailed(saved.applicationName)])
        }
    }

    private func arrangeSavedGroups(
        layout: SavedWorkspaceLayout,
        screens: [ScreenDescriptor],
        problems: [LayoutProblem],
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        arrangeSavedGroup(
            layout.groups,
            index: 0,
            screens: screens,
            problems: problems,
            layout: layout,
            completion: completion
        )
    }

    private func arrangeSavedGroup(
        _ groups: [LayoutGroup],
        index: Int,
        screens: [ScreenDescriptor],
        problems: [LayoutProblem],
        layout: SavedWorkspaceLayout,
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        guard groups.indices.contains(index) else {
            restoreActiveSpaces(
                layout.activeSpaces,
                index: 0,
                layout: layout,
                screens: screens,
                problems: problems,
                completion: completion
            )
            return
        }

        let group = groups[index]
        let next: ([LayoutProblem]) -> Void = { [weak self] nextProblems in
            self?.arrangeSavedGroup(
                groups,
                index: index + 1,
                screens: screens,
                problems: nextProblems,
                layout: layout,
                completion: completion
            )
        }

        guard let representative = representativeApplication(in: group.applications),
              let screen = resolvedScreen(for: representative, screens: screens)
        else {
            let missing = group.applications
                .filter { !isInstalledButMissing($0, in: problems) }
                .map { LayoutProblem.appNotRunning($0.applicationName) }
            next(problems + missing)
            return
        }

        spaceController.activateApplication(
            bundleIdentifier: representative.bundleIdentifier,
            onSpaceAt: group.key.spaceIndex,
            screen: screen
        ) { [weak self] activated in
            guard let self else { return }
            guard activated else {
                next(problems + [.desktopActivationFailed(representative.applicationName)])
                return
            }
            next(problems + self.placeWindows(group.applications, screens: screens))
        }
    }

    private func restoreActiveSpaces(
        _ activeSpaces: [SavedActiveSpace],
        index: Int,
        layout: SavedWorkspaceLayout,
        screens: [ScreenDescriptor],
        problems: [LayoutProblem],
        completion: @escaping ([LayoutProblem]) -> Void
    ) {
        guard activeSpaces.indices.contains(index) else {
            completion(problems)
            return
        }

        let next: () -> Void = { [weak self] in
            self?.restoreActiveSpaces(
                activeSpaces,
                index: index + 1,
                layout: layout,
                screens: screens,
                problems: problems,
                completion: completion
            )
        }

        let active = activeSpaces[index]
        let candidates = layout.applications.filter {
            $0.screenIndex == active.screenIndex && $0.spaceIndex == active.spaceIndex
        }
        guard let representative = representativeApplication(in: candidates),
              let screen = resolvedScreen(
                  displayIdentifier: active.displayIdentifier,
                  screenIndex: active.screenIndex,
                  screens: screens
              )
        else {
            next()
            return
        }

        spaceController.activateApplication(
            bundleIdentifier: representative.bundleIdentifier,
            onSpaceAt: active.spaceIndex,
            screen: screen
        ) { _ in
            next()
        }
    }

    // MARK: - Window placement

    private func placeWindows(
        _ applications: [SavedApplicationLayout],
        screens: [ScreenDescriptor]
    ) -> [LayoutProblem] {
        var problems: [LayoutProblem] = []
        for saved in applications {
            guard let app = NSRunningApplication.runningApplications(
                withBundleIdentifier: saved.bundleIdentifier
            ).first else {
                continue
            }
            guard let window = AXWindows.firstStandardWindow(for: app),
                  let targetScreen = resolvedScreen(for: saved, screens: screens)
            else {
                logger.error("No window to place for \(saved.applicationName, privacy: .public): \(AXWindows.diagnostics(for: app), privacy: .public)")
                problems.append(.windowNotFound(saved.applicationName))
                continue
            }

            AXWindows.set(
                window: window,
                frame: saved.frame.frame(in: targetScreen.visibleFrame)
            )
        }
        return problems
    }

    /// Fallback when Spaces can't be controlled: every window is sized on its
    /// screen, wherever its current desktop is.
    private func placeWindowsInPlace(
        _ applications: [SavedApplicationLayout],
        screens: [ScreenDescriptor]
    ) -> [LayoutProblem] {
        var problems: [LayoutProblem] = []
        for saved in applications {
            guard isRunning(saved.bundleIdentifier) else {
                problems.append(.appNotRunning(saved.applicationName))
                continue
            }
            guard resolvedScreen(for: saved, screens: screens) != nil else {
                problems.append(.screenMissing(saved.applicationName))
                continue
            }
            problems += placeWindows([saved], screens: screens)
        }
        return problems
    }

    // MARK: - Helpers

    private func isRunning(_ bundleIdentifier: String) -> Bool {
        !NSRunningApplication.runningApplications(
            withBundleIdentifier: bundleIdentifier
        ).isEmpty
    }

    private func isInstalledButMissing(
        _ saved: SavedApplicationLayout,
        in problems: [LayoutProblem]
    ) -> Bool {
        problems.contains(.appNotInstalled(saved.applicationName))
    }

    private func representativeApplication(
        in applications: [SavedApplicationLayout]
    ) -> SavedApplicationLayout? {
        let running = applications.filter { isRunning($0.bundleIdentifier) }
        // Activating an app with no window can't switch desktops.
        let withWindows = running.filter { saved in
            NSRunningApplication.runningApplications(
                withBundleIdentifier: saved.bundleIdentifier
            ).first.map(AXWindows.hasContentWindow(for:)) ?? false
        }
        let candidates = withWindows.isEmpty ? running : withWindows
        let frontmostIdentifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        return candidates.first { $0.bundleIdentifier != frontmostIdentifier }
            ?? candidates.first
    }

    private func resolvedScreen(
        for saved: SavedApplicationLayout,
        screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        resolvedScreen(
            displayIdentifier: saved.displayIdentifier,
            screenIndex: saved.screenIndex,
            screens: screens
        )
    }

    /// Prefers the exact display the layout was saved on; falls back to the
    /// same left-to-right position, then to the last available screen so a
    /// layout saved with more monitors still restores on fewer.
    private func resolvedScreen(
        displayIdentifier: String,
        screenIndex: Int,
        screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        if let exact = screens.first(where: {
            DisplaySnapshot(
                identifier: $0.displayIdentifier,
                isMain: $0.isMain,
                desktopCount: nil
            ).matches(savedIdentifier: displayIdentifier)
        }) {
            return exact
        }

        if screens.indices.contains(screenIndex) {
            return screens[screenIndex]
        }

        return screens.last
    }
}
