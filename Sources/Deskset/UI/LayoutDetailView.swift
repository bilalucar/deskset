import DesksetCore
import SwiftUI

/// The selected layout: summary, shortcut, preview and apps. Apply and the
/// ⋯ menu live in the window toolbar; where macOS can't put them there
/// (macOS 13) they are passed in as `actions` and sit in the header.
struct LayoutDetailView<Actions: View>: View {
    let layout: SavedWorkspaceLayout
    /// False when the title bar already shows the name.
    let showsName: Bool
    @ViewBuilder let actions: () -> Actions

    @EnvironmentObject private var model: AppModel

    private var status: LayoutStatusSummary {
        LayoutStatusSummary(
            applicationCount: layout.applications.count,
            requiredDisplayCount: layout.requiredDisplayCount,
            match: model.displayMatch(for: layout)
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let callout = status.callout {
                    DisplayMismatchCallout(callout: callout)
                }
                Divider()
                section(L("detail.shortcut")) {
                    HStack(alignment: .top) {
                        ShortcutRecorder(shortcut: layout.shortcut) { combo in
                            model.setShortcut(combo, for: layout.id)
                        }
                        Spacer()
                    }
                    if model.shortcutConflicts.contains(layout.id) {
                        Label(L("shortcut.takenBySystem"), systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                section(L("detail.preview")) {
                    LayoutPreviewView(layout: layout)
                }
                section(L("detail.apps")) {
                    AppList(layout: layout)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if showsName {
                    Text(layout.name)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(layout.name)
                }
                TimelineView(.everyMinute) { context in
                    Text(summary(now: context.date))
                        .font(showsName ? .callout : .body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(L("detail.updatedOn", layout.updatedAt.formatted(date: .long, time: .shortened)))
                }
            }
            Spacer(minLength: 8)
            actions()
        }
    }

    private func summary(now: Date) -> String {
        let updated = RelativeUpdateDate.description(for: layout.updatedAt, relativeTo: now)
            ?? L("detail.updatedJustNow")
        return L(
            "detail.summary",
            layout.applications.count,
            status.displayCount,
            max(layout.requiredDesktopCount, 1),
            updated
        )
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

/// Says in one compact box why the layout can't be applied right now.
/// The icon and the bold title carry the meaning, not just the color.
private struct DisplayMismatchCallout: View {
    let callout: LayoutStatusSummary.MismatchCallout

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("detail.mismatchTitle", callout.requiredDisplays, callout.connectedDisplays))
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(L("detail.mismatchMessage"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.orange.opacity(0.35)))
        .accessibilityElement(children: .combine)
    }
}

private struct AppList: View {
    let layout: SavedWorkspaceLayout

    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(layout.sections.enumerated()), id: \.element.id) { sectionIndex, section in
                if sectionIndex > 0 {
                    Divider()
                }
                sectionHeader(section)
                ForEach(Array(section.applications.enumerated()), id: \.element.bundleIdentifier) { index, app in
                    if index > 0 {
                        Divider().padding(.leading, 40)
                    }
                    row(app)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(.background.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    /// Names the display (and the desktop, when the display uses more than
    /// one) once, instead of repeating it on every row.
    private func sectionHeader(_ section: LayoutSection) -> some View {
        var title = layout.displayTitle(at: section.key.screenIndex)
        if section.showsDesktop {
            title += " · " + L("preview.desktop", section.key.spaceIndex + 1)
        }
        return Label(title, systemImage: layout.displayIcon(at: section.key.screenIndex))
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.04))
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ app: SavedApplicationLayout) -> some View {
        HStack(spacing: 10) {
            AppIcon(bundleIdentifier: app.bundleIdentifier, size: 20)
                .opacity(app.launchIfNeeded ? 1 : 0.5)
            Text(app.applicationName)
                .lineLimit(1)
                .truncationMode(.tail)
            if !app.launchIfNeeded {
                Image(systemName: "moon.zzz")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(L("detail.appNotLaunched"))
                    .accessibilityLabel(L("detail.appNotLaunched"))
            }
            Spacer(minLength: 8)
            Text(FramePlacement(app.frame).localizedDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
            Menu {
                menuItems(for: app)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(L("detail.appOptions"))
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
        .contextMenu { menuItems(for: app) }
    }

    @ViewBuilder
    private func menuItems(for app: SavedApplicationLayout) -> some View {
        Toggle(L("detail.appLaunchIfNeeded"), isOn: Binding(
            get: { app.launchIfNeeded },
            set: { model.setLaunchIfNeeded($0, bundleIdentifier: app.bundleIdentifier, in: layout.id) }
        ))
        Divider()
        Button(L("detail.appRemove"), role: .destructive) {
            model.removeApplication(bundleIdentifier: app.bundleIdentifier, from: layout.id)
        }
        .disabled(isOnlyApplication(app))
    }

    /// Mirrors the store rule: a layout keeps at least one app.
    private func isOnlyApplication(_ app: SavedApplicationLayout) -> Bool {
        layout.applications.allSatisfy { $0.bundleIdentifier == app.bundleIdentifier }
    }
}
