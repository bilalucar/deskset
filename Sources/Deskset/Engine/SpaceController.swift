import ApplicationServices
import AppKit
import CoreGraphics

/// Moves applications between desktops (Spaces) and switches the visible
/// desktop, confirming each step against WindowServer state.
final class SpaceController {
    private let spaces: SkyLightSpaces
    private lazy var missionControl = MissionControlController(spaces: spaces)
    private var assignmentFailureDescription = ""

    init(spaces: SkyLightSpaces = SkyLightSpaces()) {
        self.spaces = spaces
    }

    /// True when the private Spaces API resolved on this macOS version.
    var isSpacesAPIAvailable: Bool {
        spaces.isAvailable
    }

    var lastFailureDescription: String {
        assignmentFailureDescription.isEmpty
            ? missionControl.lastFailureDescription
            : assignmentFailureDescription
    }

    /// Regular desktop count on `screen`, or nil when WindowServer doesn't
    /// report the display (never treated as zero).
    func userSpaceCount(on screen: ScreenDescriptor) -> Int? {
        let count = spaces.userSpaces(on: screen).count
        return count > 0 ? count : nil
    }

    /// Adds desktops through Mission Control until `screen` has `count`.
    func ensureDesktopCount(
        _ count: Int,
        on screen: ScreenDescriptor,
        completion: @escaping (Bool) -> Void
    ) {
        assignmentFailureDescription = ""
        missionControl.ensureDesktopCount(count, on: screen, completion: completion)
    }

    /// Moves an app to an existing desktop. Never creates desktops: that is
    /// done once per display up front, so a failure here can't snowball into
    /// extra desktops on every apply.
    func assignApplication(
        bundleIdentifier: String,
        toSpaceAt spaceIndex: Int,
        on screen: ScreenDescriptor,
        completion: @escaping (Bool) -> Void
    ) {
        assignmentFailureDescription = ""

        let desktops = spaces.userSpaces(on: screen)
        guard let spaceIdentifier = desktops[safe: spaceIndex] else {
            assignmentFailureDescription = desktops.isEmpty
                ? "Desktops of display \(screen.displayIdentifier) could not be read"
                : "Desktop \(spaceIndex + 1) does not exist (display has \(desktops.count))"
            completion(false)
            return
        }
        guard let application = NSRunningApplication.runningApplications(
            withBundleIdentifier: bundleIdentifier
        ).first else {
            assignmentFailureDescription = "\(bundleIdentifier) is not running"
            completion(false)
            return
        }

        assignAndConfirm(
            processIdentifier: application.processIdentifier,
            to: spaceIdentifier,
            completion: completion
        )
    }

    func activateApplication(
        bundleIdentifier: String,
        onSpaceAt spaceIndex: Int,
        screen: ScreenDescriptor,
        completion: @escaping (Bool) -> Void
    ) {
        guard let application = NSRunningApplication.runningApplications(
            withBundleIdentifier: bundleIdentifier
        ).first,
            let spaceIdentifier = spaces.userSpaces(on: screen)[safe: spaceIndex]
        else {
            completion(false)
            return
        }

        activateAndConfirm(
            application,
            spaceIdentifier: spaceIdentifier,
            screen: screen,
            completion: completion
        )
    }

    private func activateAndConfirm(
        _ application: NSRunningApplication,
        spaceIdentifier: UInt64,
        screen: ScreenDescriptor,
        completion: @escaping (Bool) -> Void
    ) {
        application.unhide()
        application.activate(options: [
            .activateAllWindows,
            .activateIgnoringOtherApps
        ])
        pollActiveSpace(
            spaceIdentifier,
            on: screen,
            attemptsRemaining: 30,
            completion: completion
        )
    }

    private func pollActiveSpace(
        _ spaceIdentifier: UInt64,
        on screen: ScreenDescriptor,
        attemptsRemaining: Int,
        completion: @escaping (Bool) -> Void
    ) {
        if spaces.currentSpace(on: screen) == spaceIdentifier {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                completion(true)
            }
            return
        }

        guard attemptsRemaining > 1 else {
            assignmentFailureDescription = "Space \(spaceIdentifier) could not be activated"
            completion(false)
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.pollActiveSpace(
                spaceIdentifier,
                on: screen,
                attemptsRemaining: attemptsRemaining - 1,
                completion: completion
            )
        }
    }

    private func assignAndConfirm(
        processIdentifier: pid_t,
        to spaceIdentifier: UInt64,
        completion: @escaping (Bool) -> Void
    ) {
        guard spaces.assign(
            processIdentifier: processIdentifier,
            to: spaceIdentifier
        ) else {
            assignmentFailureDescription = "PID \(processIdentifier), Space \(spaceIdentifier): assign call failed"
            completion(false)
            return
        }

        pollAssignment(
            processIdentifier: processIdentifier,
            spaceIdentifier: spaceIdentifier,
            attemptsRemaining: 20,
            completion: completion
        )
    }

    private func pollAssignment(
        processIdentifier: pid_t,
        spaceIdentifier: UInt64,
        attemptsRemaining: Int,
        completion: @escaping (Bool) -> Void
    ) {
        if spaces.process(processIdentifier, isOn: spaceIdentifier) {
            completion(true)
            return
        }

        guard attemptsRemaining > 1 else {
            assignmentFailureDescription = "PID \(processIdentifier), Space \(spaceIdentifier): "
                + spaces.processDiagnostics(processIdentifier)
            completion(false)
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.pollAssignment(
                processIdentifier: processIdentifier,
                spaceIdentifier: spaceIdentifier,
                attemptsRemaining: attemptsRemaining - 1,
                completion: completion
            )
        }
    }
}

extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
