import CoreGraphics
import Foundation

// Pure helpers behind the layout preview and the app list.

/// Where a window sits on its display, in words people use for window
/// snapping ("Left half"), instead of percentages.
public enum FramePlacement: String, CaseIterable, Sendable {
    case fullScreen
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeftQuarter, topRightQuarter, bottomLeftQuarter, bottomRightQuarter
    case leftThird, centerThird, rightThird
    case leftTwoThirds, rightTwoThirds
    case custom

    /// Default slack on each edge, so windows that stop short of the menu
    /// bar or Dock, or reach a little under them, still count.
    public static let defaultTolerance: CGFloat = 0.03

    /// Edges as fractions of the display: minX, minY, maxX, maxY
    /// (y grows downwards, like `NormalizedRect`).
    private var edges: (CGFloat, CGFloat, CGFloat, CGFloat)? {
        let third: CGFloat = 1.0 / 3.0
        switch self {
        case .fullScreen: return (0, 0, 1, 1)
        case .leftHalf: return (0, 0, 0.5, 1)
        case .rightHalf: return (0.5, 0, 1, 1)
        case .topHalf: return (0, 0, 1, 0.5)
        case .bottomHalf: return (0, 0.5, 1, 1)
        case .topLeftQuarter: return (0, 0, 0.5, 0.5)
        case .topRightQuarter: return (0.5, 0, 1, 0.5)
        case .bottomLeftQuarter: return (0, 0.5, 0.5, 1)
        case .bottomRightQuarter: return (0.5, 0.5, 1, 1)
        case .leftThird: return (0, 0, third, 1)
        case .centerThird: return (third, 0, 2 * third, 1)
        case .rightThird: return (2 * third, 0, 1, 1)
        case .leftTwoThirds: return (0, 0, 2 * third, 1)
        case .rightTwoThirds: return (third, 0, 1, 1)
        case .custom: return nil
        }
    }

    /// Describes `frame`. Parts outside the display (under the menu bar or
    /// Dock, or off-screen) are ignored first; every remaining edge must
    /// then be within `tolerance` of a named placement.
    public init(_ frame: NormalizedRect, tolerance: CGFloat = FramePlacement.defaultTolerance) {
        let values = [frame.x, frame.y, frame.width, frame.height]
        guard values.allSatisfy(\.isFinite) else {
            self = .custom
            return
        }
        let minX = Self.clamp(frame.x)
        let minY = Self.clamp(frame.y)
        let maxX = Self.clamp(frame.x + frame.width)
        let maxY = Self.clamp(frame.y + frame.height)
        // Nothing (or almost nothing) of the window is on the display.
        guard maxX - minX > tolerance, maxY - minY > tolerance else {
            self = .custom
            return
        }
        // A rounding error must not push an edge that is exactly on the
        // tolerance outside it.
        let slack = tolerance + 1e-9
        for placement in Self.allCases {
            guard let target = placement.edges else { continue }
            if abs(minX - target.0) <= slack, abs(minY - target.1) <= slack,
               abs(maxX - target.2) <= slack, abs(maxY - target.3) <= slack {
                self = placement
                return
            }
        }
        self = .custom
    }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }
}

/// One display's apps on one desktop, as listed in the manager.
public struct LayoutSection: Equatable, Sendable, Identifiable {
    public let key: LayoutGroup.Key
    /// The monitor's name, or nil when the layout didn't record it.
    public let displayName: String?
    /// False when this display uses a single desktop in the layout, so
    /// "Desktop 1" would only be noise.
    public let showsDesktop: Bool
    public let applications: [SavedApplicationLayout]

    public var id: LayoutGroup.Key { key }
}

extension SavedWorkspaceLayout {
    /// Displays that have apps, left to right.
    public var screenIndices: [Int] {
        Array(Set(applications.map(\.screenIndex))).sorted()
    }

    /// Desktops (Spaces) with apps on `screenIndex`, in order.
    public func desktopIndices(onScreen screenIndex: Int) -> [Int] {
        Array(Set(applications.filter { $0.screenIndex == screenIndex }.map(\.spaceIndex))).sorted()
    }

    /// Whether desktops on `screenIndex` need a caption: when the layout
    /// uses more than one of them, or its only one isn't the first desktop
    /// (applying will move windows there, so the user must be able to see it).
    public func showsDesktopCaptions(onScreen screenIndex: Int) -> Bool {
        let indices = desktopIndices(onScreen: screenIndex)
        return indices.count > 1 || indices.first.map { $0 != 0 } == true
    }

    /// The saved display at `screenIndex`, if displays were recorded.
    public func display(at screenIndex: Int) -> SavedDisplay? {
        displays.indices.contains(screenIndex) ? displays[screenIndex] : nil
    }

    /// The monitor's name for `screenIndex`. When several displays share a
    /// name (two identical monitors) the display number is added, so they
    /// stay distinguishable. Nil when no name was recorded; the UI then
    /// falls back to "Display N".
    public func displayName(at screenIndex: Int) -> String? {
        guard let name = Self.cleanName(display(at: screenIndex)?.name) else { return nil }
        let sameName = displays.filter { Self.cleanName($0.name) == name }.count
        return sameName > 1 ? "\(name) (\(screenIndex + 1))" : name
    }

    /// Width / height of the area windows were positioned in on
    /// `screenIndex`, when the layout recorded it.
    public func aspectRatio(onScreen screenIndex: Int) -> Double? {
        display(at: screenIndex)?.aspectRatio
    }

    /// The app list: one section per display and desktop, in display order.
    public var sections: [LayoutSection] {
        groups.map { group in
            LayoutSection(
                key: group.key,
                displayName: displayName(at: group.key.screenIndex),
                showsDesktop: showsDesktopCaptions(onScreen: group.key.screenIndex),
                applications: group.applications
            )
        }
    }

    private static func cleanName(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        return trimmed
    }
}

/// A window drawn in the preview. Apps whose windows have (nearly) the same
/// frame, typically several full-size apps on one desktop, share one.
public struct PreviewWindow: Equatable, Sendable {
    public let frame: NormalizedRect
    public let applications: [SavedApplicationLayout]

    /// Windows in drawing order: largest first, so smaller windows sit on
    /// top and stay visible. Equal areas keep their input order.
    public static func stacked(_ applications: [SavedApplicationLayout]) -> [PreviewWindow] {
        var stacks: [(frame: NormalizedRect, apps: [SavedApplicationLayout])] = []
        for app in applications {
            if let index = stacks.firstIndex(where: { sameFrame($0.frame, app.frame) }) {
                stacks[index].apps.append(app)
            } else {
                stacks.append((app.frame, [app]))
            }
        }
        let ordered = stacks.enumerated().sorted { lhs, rhs in
            let left = area(lhs.element.frame)
            let right = area(rhs.element.frame)
            return left == right ? lhs.offset < rhs.offset : left > right
        }
        return ordered.map { PreviewWindow(frame: $0.element.frame, applications: $0.element.apps) }
    }

    static func sameFrame(_ lhs: NormalizedRect, _ rhs: NormalizedRect) -> Bool {
        let tolerance: CGFloat = 0.04
        return abs(lhs.x - rhs.x) < tolerance && abs(lhs.y - rhs.y) < tolerance
            && abs(lhs.width - rhs.width) < tolerance && abs(lhs.height - rhs.height) < tolerance
    }

    private static func area(_ frame: NormalizedRect) -> CGFloat {
        max(frame.width, 0) * max(frame.height, 0)
    }
}

public enum PreviewGeometry {
    /// The largest axis-aligned part of `rect` not covered by any of
    /// `obstacles` (windows drawn on top). Used to place a window's icon
    /// and label where they stay visible. Nil when `rect` is fully covered.
    public static func largestUncoveredRect(in rect: CGRect, excluding obstacles: [CGRect]) -> CGRect? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        // Maximal free rectangles: each obstacle splits every free
        // rectangle it touches into the (overlapping) strips around it.
        var free = [rect]
        for obstacle in obstacles {
            var next: [CGRect] = []
            for candidate in free {
                let overlap = candidate.intersection(obstacle)
                guard !overlap.isNull, overlap.width > 0, overlap.height > 0 else {
                    next.append(candidate)
                    continue
                }
                let strips = [
                    CGRect(x: candidate.minX, y: candidate.minY,
                           width: overlap.minX - candidate.minX, height: candidate.height),
                    CGRect(x: overlap.maxX, y: candidate.minY,
                           width: candidate.maxX - overlap.maxX, height: candidate.height),
                    CGRect(x: candidate.minX, y: candidate.minY,
                           width: candidate.width, height: overlap.minY - candidate.minY),
                    CGRect(x: candidate.minX, y: overlap.maxY,
                           width: candidate.width, height: candidate.maxY - overlap.maxY)
                ]
                next.append(contentsOf: strips.filter { $0.width > 0.5 && $0.height > 0.5 })
            }
            // Drop rectangles contained in another to keep the set small.
            free = next.enumerated().filter { index, candidate in
                !next.enumerated().contains { other, container in
                    other != index && container.contains(candidate)
                        && (container != candidate || other < index)
                }
            }.map(\.element)
        }
        return free.max { lhs, rhs in
            let left = lhs.width * lhs.height
            let right = rhs.width * rhs.height
            if left != right { return left < right }
            // Prefer the one nearer the top-left, for a stable result.
            return (lhs.minY, lhs.minX) > (rhs.minY, rhs.minX)
        }
    }

    /// Size of a preview tile for a display: `maxWidth` wide at the
    /// display's aspect ratio (16:10 when unknown), shrunk to fit
    /// `maxHeight` for portrait displays. Extreme ratios are limited so a
    /// tile never becomes a sliver.
    public static func tileSize(aspectRatio: Double?, maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        let ratio = CGFloat(min(max(aspectRatio ?? 1.6, 0.5), 4))
        var width = maxWidth
        var height = width / ratio
        if height > maxHeight {
            height = maxHeight
            width = height * ratio
        }
        return CGSize(width: width.rounded(), height: height.rounded())
    }
}
