import AppKit
import ApplicationServices

/// Drives Mission Control through its accessibility tree to create desktops,
/// which has no public or private API equivalent.
final class MissionControlController {
    private let spaces: SkyLightSpaces
    private(set) var lastFailureDescription = ""

    /// macOS allows at most 16 desktops per display.
    static let maximumDesktops = 16

    init(spaces: SkyLightSpaces) {
        self.spaces = spaces
    }

    /// Adds desktops on `screen` until it has at least `count` of them.
    func ensureDesktopCount(
        _ count: Int,
        on screen: ScreenDescriptor,
        completion: @escaping (Bool) -> Void
    ) {
        lastFailureDescription = ""
        let target = min(count, Self.maximumDesktops)
        let existing = spaces.userSpaces(on: screen).count
        guard existing > 0 else {
            // An unreadable display must never look like "zero desktops",
            // or every apply would add more.
            lastFailureDescription = "Desktops of display \(screen.displayIdentifier) could not be read"
            completion(false)
            return
        }
        guard existing < target else {
            completion(true)
            return
        }

        guard openMissionControl() else {
            lastFailureDescription = "Mission Control could not be opened"
            completion(false)
            return
        }

        withMissionControlDisplay(matching: screen.fullFrame) { [weak self] display in
            guard let self else { return }
            guard let display else {
                self.closeMissionControl()
                completion(false)
                return
            }
            guard let addButton = self.descendant(
                of: display,
                withIdentifier: "mc.spaces.add"
            ) else {
                self.lastFailureDescription = "Add Desktop button not found in Mission Control"
                self.closeMissionControl()
                completion(false)
                return
            }

            self.pressAddButton(
                addButton,
                timesRemaining: target - existing,
                until: { self.spaces.userSpaces(on: screen).count >= target }
            ) { pressed in
                guard pressed else {
                    self.lastFailureDescription = "Add Desktop button could not be pressed"
                    self.closeMissionControl()
                    completion(false)
                    return
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    self.closeMissionControl()

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        let count = self.spaces.userSpaces(on: screen).count
                        if count < target {
                            self.lastFailureDescription = "Desktop was added but did not appear in the Space list"
                        }
                        completion(count >= target)
                    }
                }
            }
        }
    }

    /// Presses Add Desktop at most `timesRemaining` times, re-checking the
    /// real desktop count before each press so a slow WindowServer update
    /// can't make us overshoot.
    private func pressAddButton(
        _ button: AXUIElement,
        timesRemaining: Int,
        until isDone: @escaping () -> Bool,
        completion: @escaping (Bool) -> Void
    ) {
        guard timesRemaining > 0, !isDone() else {
            completion(true)
            return
        }
        guard AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else {
            completion(false)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.pressAddButton(
                button,
                timesRemaining: timesRemaining - 1,
                until: isDone,
                completion: completion
            )
        }
    }

    private func missionControlDisplay(matching screenFrame: CGRect) -> AXUIElement? {
        let displays = missionControlDisplays()

        guard !displays.isEmpty else {
            lastFailureDescription = "mc.display not found in WindowManager"
            return nil
        }

        return displays.max { lhs, rhs in
            intersectionArea(frame(of: lhs), screenFrame)
                < intersectionArea(frame(of: rhs), screenFrame)
        }
    }

    private func openMissionControl() -> Bool {
        if !missionControlDisplays().isEmpty {
            return true
        }

        return spaces.toggleMissionControl()
    }

    private func withMissionControlDisplay(
        matching screenFrame: CGRect,
        completion: @escaping (AXUIElement?) -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self else { return }

            if let display = self.missionControlDisplay(matching: screenFrame) {
                completion(display)
                return
            }

            // If Mission Control was already open but its AX tree was not built yet,
            // the first toggle may have closed it. Toggle once more and retry.
            guard self.spaces.toggleMissionControl() else {
                completion(nil)
                return
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                completion(self.missionControlDisplay(matching: screenFrame))
            }
        }
    }

    private func closeMissionControl() {
        if !missionControlDisplays().isEmpty {
            _ = spaces.toggleMissionControl()
        }
    }

    private func missionControlDisplays() -> [AXUIElement] {
        guard let app = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.WindowManager"
        ).first else {
            lastFailureDescription = "WindowManager process not found"
            return []
        }

        let application = AXUIElementCreateApplication(app.processIdentifier)
        return descendants(
            of: application,
            withIdentifier: "mc.display"
        )
    }

    private func descendant(
        of element: AXUIElement,
        withIdentifier identifier: String
    ) -> AXUIElement? {
        descendants(of: element, withIdentifier: identifier).first
    }

    private func descendants(
        of element: AXUIElement,
        withIdentifier identifier: String
    ) -> [AXUIElement] {
        var matches: [AXUIElement] = []

        for child in children(of: element) {
            if accessibilityIdentifier(of: child) == identifier {
                matches.append(child)
            }

            matches.append(contentsOf: descendants(of: child, withIdentifier: identifier))
        }

        return matches
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        var rawChildren: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXChildrenAttribute as CFString,
            &rawChildren
        ) == .success else {
            return []
        }

        return rawChildren as? [AXUIElement] ?? []
    }

    private func accessibilityIdentifier(of element: AXUIElement) -> String? {
        var rawIdentifier: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            "AXIdentifier" as CFString,
            &rawIdentifier
        ) == .success else {
            return nil
        }

        return rawIdentifier as? String
    }

    private func frame(of element: AXUIElement) -> CGRect {
        var rawPosition: CFTypeRef?
        var rawSize: CFTypeRef?

        guard AXUIElementCopyAttributeValue(
            element,
            kAXPositionAttribute as CFString,
            &rawPosition
        ) == .success,
            AXUIElementCopyAttributeValue(
                element,
                kAXSizeAttribute as CFString,
                &rawSize
            ) == .success,
            let rawPosition,
            let rawSize,
            CFGetTypeID(rawPosition) == AXValueGetTypeID(),
            CFGetTypeID(rawSize) == AXValueGetTypeID()
        else {
            return .null
        }

        let position = unsafeBitCast(rawPosition, to: AXValue.self)
        let size = unsafeBitCast(rawSize, to: AXValue.self)

        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &origin),
              AXValueGetValue(size, .cgSize, &dimensions)
        else {
            return .null
        }

        return CGRect(origin: origin, size: dimensions)
    }

    private func intersectionArea(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let intersection = lhs.intersection(rhs)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
