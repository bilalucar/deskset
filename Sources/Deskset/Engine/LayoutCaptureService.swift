import AppKit
import CoreGraphics
import DesksetCore

final class LayoutCaptureService {
    private let screenProvider = ScreenProvider()
    private let spaces: SkyLightSpaces

    init(spaces: SkyLightSpaces = SkyLightSpaces()) {
        self.spaces = spaces
    }

    func capture(name: String = "") -> SavedWorkspaceLayout {
        let screens = screenProvider.screensFromLeftToRight()
        let activeSpaces: [SavedActiveSpace] = screens.enumerated().compactMap { pair in
            let (index, screen) = pair
            guard let current = spaces.currentSpace(on: screen),
                let spaceIndex = spaces.userSpaces(on: screen).firstIndex(of: current)
            else {
                return nil
            }

            return SavedActiveSpace(
                screenIndex: index,
                displayIdentifier: screen.displayIdentifier,
                spaceIndex: spaceIndex
            )
        }

        guard let rawWindows = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return SavedWorkspaceLayout(
                name: name,
                applications: [],
                activeSpaces: activeSpaces,
                displays: screens.map(\.savedDisplay)
            )
        }

        var largestWindowByBundle: [String: SavedApplicationLayout] = [:]
        var largestAreaByBundle: [String: CGFloat] = [:]

        for info in rawWindows {
            guard let layer = info[kCGWindowLayer as String] as? NSNumber,
                  layer.intValue == 0,
                  let ownerPID = info[kCGWindowOwnerPID as String] as? NSNumber,
                  let application = NSRunningApplication(
                      processIdentifier: ownerPID.int32Value
                  ),
                  application.activationPolicy == .regular,
                  let bundleIdentifier = application.bundleIdentifier,
                  bundleIdentifier != Bundle.main.bundleIdentifier,
                  let windowIdentifier = info[kCGWindowNumber as String] as? NSNumber,
                  let frame = frame(from: info),
                  frame.width >= 120,
                  frame.height >= 80,
                  let screenIndex = bestScreenIndex(for: frame, screens: screens)
            else {
                continue
            }

            let screen = screens[screenIndex]
            let windowSpaces = spaces.spaceIdentifiers(
                for: CGWindowID(windowIdentifier.uint32Value)
            )
            let userSpaces = spaces.userSpaces(on: screen)
            let spaceIndex = windowSpaces.compactMap {
                userSpaces.firstIndex(of: $0)
            }.first ?? currentSpaceIndex(on: screen)
            let area = frame.width * frame.height

            guard area > (largestAreaByBundle[bundleIdentifier] ?? 0) else {
                continue
            }

            largestAreaByBundle[bundleIdentifier] = area
            largestWindowByBundle[bundleIdentifier] = SavedApplicationLayout(
                bundleIdentifier: bundleIdentifier,
                applicationName: application.localizedName ?? bundleIdentifier,
                screenIndex: screenIndex,
                displayIdentifier: screen.displayIdentifier,
                spaceIndex: spaceIndex,
                frame: NormalizedRect(frame: frame, in: screen.visibleFrame)
            )
        }

        let applications = largestWindowByBundle.values.sorted {
            if $0.screenIndex == $1.screenIndex {
                if $0.spaceIndex == $1.spaceIndex {
                    return $0.applicationName.localizedStandardCompare(
                        $1.applicationName
                    ) == .orderedAscending
                }
                return $0.spaceIndex < $1.spaceIndex
            }
            return $0.screenIndex < $1.screenIndex
        }

        return SavedWorkspaceLayout(
            name: name,
            applications: applications,
            activeSpaces: activeSpaces,
            displays: screens.map(\.savedDisplay)
        )
    }

    private func frame(from info: [String: Any]) -> CGRect? {
        guard let bounds = info[kCGWindowBounds as String] as? [String: Any],
              let x = bounds["X"] as? NSNumber,
              let y = bounds["Y"] as? NSNumber,
              let width = bounds["Width"] as? NSNumber,
              let height = bounds["Height"] as? NSNumber
        else {
            return nil
        }

        return CGRect(
            x: x.doubleValue,
            y: y.doubleValue,
            width: width.doubleValue,
            height: height.doubleValue
        )
    }

    private func bestScreenIndex(
        for frame: CGRect,
        screens: [ScreenDescriptor]
    ) -> Int? {
        screens.indices.max { lhs, rhs in
            intersectionArea(frame, screens[lhs].fullFrame)
                < intersectionArea(frame, screens[rhs].fullFrame)
        }.flatMap { index in
            intersectionArea(frame, screens[index].fullFrame) > 0 ? index : nil
        }
    }

    private func currentSpaceIndex(on screen: ScreenDescriptor) -> Int {
        guard let current = spaces.currentSpace(on: screen),
              let index = spaces.userSpaces(on: screen).firstIndex(of: current)
        else {
            return 0
        }

        return index
    }

    private func intersectionArea(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let intersection = lhs.intersection(rhs)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
