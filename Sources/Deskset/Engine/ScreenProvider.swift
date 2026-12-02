import AppKit
import DesksetCore

struct ScreenDescriptor {
    let visibleFrame: CGRect
    let fullFrame: CGRect
    /// The display's UUID. WindowServer reports Spaces under this key; some
    /// macOS configurations use "Main" for the main display instead.
    let displayIdentifier: String
    let isMain: Bool
    let isBuiltIn: Bool
    /// Backing scale factor (2 on Retina displays).
    var scale: CGFloat = 1
    /// The name macOS shows for the monitor, e.g. "LG UltraFine".
    var name: String?

    /// Keys WindowServer may use for this display, most specific first.
    var spacesKeys: [String] {
        isMain ? [displayIdentifier, "Main"] : [displayIdentifier]
    }
}

extension ScreenDescriptor {
    var savedDisplay: SavedDisplay {
        SavedDisplay(
            identifier: displayIdentifier,
            isBuiltIn: isBuiltIn,
            name: name,
            visibleWidth: Double(visibleFrame.width),
            visibleHeight: Double(visibleFrame.height)
        )
    }

    var connectedDisplay: ConnectedDisplay {
        ConnectedDisplay(identifier: displayIdentifier, isBuiltIn: isBuiltIn, isMain: isMain)
    }
}

struct ScreenProvider {
    /// Connected displays left to right, for matching layouts.
    func connectedDisplays() -> [ConnectedDisplay] {
        screensFromLeftToRight().map(\.connectedDisplay)
    }

    func screensFromLeftToRight() -> [ScreenDescriptor] {
        let screens = NSScreen.screens.sorted { lhs, rhs in
            if lhs.frame.minX == rhs.frame.minX {
                return lhs.frame.maxY > rhs.frame.maxY
            }

            return lhs.frame.minX < rhs.frame.minX
        }

        guard let desktopTop = NSScreen.screens.first?.frame.maxY else {
            return []
        }

        return screens.compactMap { screen in
            guard let displayNumber = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber else {
                return nil
            }

            let displayID = CGDirectDisplayID(displayNumber.uint32Value)
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
                  let uuidString = CFUUIDCreateString(nil, uuid)
            else {
                return nil
            }

            return ScreenDescriptor(
                visibleFrame: accessibilityFrame(
                    for: screen.visibleFrame,
                    desktopTop: desktopTop
                ),
                fullFrame: accessibilityFrame(
                    for: screen.frame,
                    desktopTop: desktopTop
                ),
                displayIdentifier: uuidString as String,
                isMain: displayID == CGMainDisplayID(),
                isBuiltIn: CGDisplayIsBuiltin(displayID) != 0,
                scale: screen.backingScaleFactor,
                name: screen.localizedName
            )
        }
    }

    private func accessibilityFrame(for appKitFrame: CGRect, desktopTop: CGFloat) -> CGRect {
        CGRect(
            x: appKitFrame.minX,
            y: desktopTop - appKitFrame.maxY,
            width: appKitFrame.width,
            height: appKitFrame.height
        )
    }
}
