import DesksetCore
import SwiftUI

/// A miniature map of a layout: one tile per display, one row per desktop,
/// with each window drawn at its saved position and size.
struct LayoutPreviewView: View {
    let layout: SavedWorkspaceLayout

    /// Shrinks tiles as displays are added so three monitors still fit.
    private var maxTileWidth: CGFloat {
        switch layout.screenIndices.count {
        case ...2: return 220
        case 3: return 158
        default: return 124
        }
    }

    private func tileSize(forScreen screen: Int) -> CGSize {
        PreviewGeometry.tileSize(
            aspectRatio: layout.aspectRatio(onScreen: screen),
            maxWidth: maxTileWidth,
            maxHeight: 180
        )
    }

    var body: some View {
        if layout.applications.isEmpty {
            Text(L("preview.empty"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(layout.screenIndices, id: \.self) { screen in
                        screenColumn(screen)
                    }
                }
                .padding(2)
            }
        }
    }

    private func screenColumn(_ screen: Int) -> some View {
        let groups = layout.groups.filter { $0.key.screenIndex == screen }
        let size = tileSize(forScreen: screen)
        let title = layout.displayTitle(at: screen)
        let showsDesktops = layout.showsDesktopCaptions(onScreen: screen)
        return VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: layout.displayIcon(at: screen))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: max(size.width, maxTileWidth), alignment: .leading)
                .help(title)
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 4) {
                    DesktopTile(windows: PreviewWindow.stacked(group.applications))
                        .frame(width: size.width, height: size.height)
                    if showsDesktops {
                        Text(L("preview.desktop", group.key.spaceIndex + 1))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

extension SavedWorkspaceLayout {
    /// The monitor's name, or "Display N" for layouts saved before names
    /// were recorded.
    func displayTitle(at screenIndex: Int) -> String {
        displayName(at: screenIndex) ?? L("preview.display", screenIndex + 1)
    }

    /// SF Symbol for the display: a laptop for the built-in screen.
    func displayIcon(at screenIndex: Int) -> String {
        display(at: screenIndex)?.isBuiltIn == true ? "laptopcomputer" : "display"
    }
}

extension FramePlacement {
    var localizedDescription: String {
        switch self {
        case .fullScreen: return L("placement.fullScreen")
        case .leftHalf: return L("placement.leftHalf")
        case .rightHalf: return L("placement.rightHalf")
        case .topHalf: return L("placement.topHalf")
        case .bottomHalf: return L("placement.bottomHalf")
        case .topLeftQuarter: return L("placement.topLeftQuarter")
        case .topRightQuarter: return L("placement.topRightQuarter")
        case .bottomLeftQuarter: return L("placement.bottomLeftQuarter")
        case .bottomRightQuarter: return L("placement.bottomRightQuarter")
        case .leftThird: return L("placement.leftThird")
        case .centerThird: return L("placement.centerThird")
        case .rightThird: return L("placement.rightThird")
        case .leftTwoThirds: return L("placement.leftTwoThirds")
        case .rightTwoThirds: return L("placement.rightTwoThirds")
        case .custom: return L("placement.custom")
        }
    }
}

private struct DesktopTile: View {
    /// Bottom to top.
    let windows: [PreviewWindow]

    private static let inset: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            let rects = windows.map { Self.rect(for: $0.frame, in: proxy.size) }
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.quaternary)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.separator)

                ForEach(Array(windows.enumerated()), id: \.offset) { index, window in
                    let rect = rects[index]
                    // Icons and label go where windows drawn on top leave
                    // this one visible.
                    let visible = PreviewGeometry.largestUncoveredRect(
                        in: rect.insetBy(dx: 2, dy: 2),
                        excluding: Array(rects[(index + 1)...])
                    )
                    WindowTile(
                        apps: window.applications,
                        contentRect: visible.map {
                            $0.offsetBy(dx: -rect.minX, dy: -rect.minY)
                        }
                    )
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                }
            }
        }
    }

    private static func rect(for frame: NormalizedRect, in size: CGSize) -> CGRect {
        let available = CGSize(width: size.width - inset * 2, height: size.height - inset * 2)
        let x = min(max(frame.x, 0), 1)
        let y = min(max(frame.y, 0), 1)
        let width = min(max(frame.width, 0.08), 1 - x)
        let height = min(max(frame.height, 0.08), 1 - y)
        return CGRect(
            x: inset + available.width * x + 1,
            y: inset + available.height * y + 1,
            width: max(available.width * width - 2, 12),
            height: max(available.height * height - 2, 12)
        )
    }
}

private struct WindowTile: View {
    let apps: [SavedApplicationLayout]
    /// The part of the window not hidden by windows on top, in the
    /// window's own coordinates; nil when it is fully covered.
    let contentRect: CGRect?

    private var names: String {
        apps.map(\.applicationName).joined(separator: ", ")
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.accentColor.opacity(0.16))
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.background))
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1)
            if let contentRect {
                content(fitting: contentRect.size)
                    .frame(width: contentRect.width, height: contentRect.height)
                    .offset(x: contentRect.minX, y: contentRect.minY)
            }
        }
        .contentShape(Rectangle())
        .help(names)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names)
    }

    /// Icons always fit what is visible; the label is left out rather than
    /// squeezed or overlapping when there is no room for it.
    @ViewBuilder
    private func content(fitting size: CGSize) -> some View {
        // Small windows (a VPN client over a full-screen browser) still get
        // a recognisable icon, down to 10 pt.
        let iconSize: CGFloat = size.width >= 40 && size.height >= 34
            ? 22
            : max(min(14, size.width - 2, size.height - 2).rounded(.down), 10)
        let overlap: CGFloat = 4
        let room = size.width < iconSize ? 0 : Int((size.width - iconSize) / (iconSize - overlap)) + 1
        let iconCount = min(apps.count, 4, max(room, 0))
        let showsIcons = iconCount > 0 && size.height >= iconSize
        let showsLabel = showsIcons && size.width >= 56 && size.height >= iconSize + 22
        if showsIcons {
            VStack(spacing: 3) {
                HStack(spacing: -overlap) {
                    ForEach(apps.prefix(iconCount), id: \.bundleIdentifier) { app in
                        AppIcon(bundleIdentifier: app.bundleIdentifier, size: iconSize)
                    }
                }
                if showsLabel {
                    Text(names)
                        .font(.system(size: 9, weight: .medium))
                        .lineLimit(size.height >= iconSize + 34 ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .truncationMode(.tail)
                        .padding(.horizontal, 3)
                }
            }
        }
    }
}
