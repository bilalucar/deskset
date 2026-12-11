import AppKit
import DesksetCore
import SwiftUI
import UniformTypeIdentifiers

/// The app's one main window, laid out like System Settings: a sidebar
/// with a search field, the saved layouts and the settings panes; the
/// detail column shows the selected layout or pane.
struct MainWindowView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var state: MainWindowState
    @State private var showingNewLayout = false
    @State private var renamingID: UUID?
    @State private var deletingID: UUID?
    @State private var replacingID: UUID?

    /// The window title for a sidebar selection.
    static func title(for selection: SidebarDestination?, layouts: [SavedWorkspaceLayout]) -> String {
        switch selection {
        case let .layout(id):
            return layouts.first { $0.id == id }?.name ?? AppInfo.name
        case let .settings(section):
            return section.title
        case nil:
            return AppInfo.name
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 320)
        } detail: {
            VStack(spacing: 0) {
                if !model.isTrusted && state.selection != .settings(.permissions) {
                    PermissionBanner()
                }
                if let banner = model.banner {
                    BannerView(
                        banner: banner,
                        onDismiss: { model.banner = nil },
                        onAction: { action in
                            switch action {
                            case .undo: model.undoLastApply()
                            }
                        }
                    )
                }
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(Self.title(for: state.selection, layouts: model.layouts))
        }
        .searchable(text: $state.searchText, placement: .sidebar, prompt: L("sidebar.search"))
        .sheet(isPresented: $showingNewLayout) {
            NewLayoutSheet(onSaved: state.showSelectedLayout).environmentObject(model)
        }
        .sheet(item: Binding(
            get: { renamingID.map(IdentifiedUUID.init) },
            set: { renamingID = $0?.id }
        )) { item in
            RenameSheet(layoutID: item.id).environmentObject(model)
        }
        .confirmationDialog(
            L("manager.deleteConfirmTitle", deletingName),
            isPresented: Binding(get: { deletingID != nil }, set: { if !$0 { deletingID = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("manager.delete"), role: .destructive) {
                if let deletingID { model.delete(id: deletingID) }
                deletingID = nil
            }
        } message: {
            Text(L("manager.deleteConfirmMessage"))
        }
        .sheet(item: Binding(
            get: { replacingID.flatMap { id in model.layouts.first { $0.id == id } } },
            set: { replacingID = $0?.id }
        )) { layout in
            NewLayoutSheet(replacing: layout).environmentObject(model)
        }
        .onAppear(perform: consumeNewLayoutRequest)
        .onChange(of: model.pendingNewLayoutRequest) { _ in consumeNewLayoutRequest() }
    }

    private var deletingName: String {
        name(of: deletingID)
    }

    private func name(of id: UUID?) -> String {
        id.flatMap { id in model.layouts.first { $0.id == id }?.name } ?? ""
    }

    private func consumeNewLayoutRequest() {
        if model.pendingNewLayoutRequest {
            model.pendingNewLayoutRequest = false
            showingNewLayout = true
        }
    }

    // MARK: Sidebar

    private var isSearching: Bool {
        !state.searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var visibleLayouts: [SavedWorkspaceLayout] {
        SidebarSearch.layouts(model.layouts, matching: state.searchText)
    }

    private var visibleSections: [SettingsSection] {
        SidebarSearch.sections(matching: state.searchText) { $0.title }
    }

    private var sidebar: some View {
        let layouts = visibleLayouts
        let sections = visibleSections
        return List(selection: $state.selection) {
            if !layouts.isEmpty || !isSearching {
                Section(L("manager.layouts")) {
                    if model.layouts.isEmpty {
                        Text(L("manager.sidebarEmpty"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 2)
                    }
                    ForEach(layouts) { layout in
                        SidebarRow(
                            layout: layout,
                            isApplying: model.applyingLayoutID == layout.id,
                            status: status(of: layout)
                        )
                        .tag(SidebarDestination.layout(layout.id))
                        .contextMenu {
                            Button(L("manager.apply")) { model.apply(id: layout.id) }
                                .disabled(model.isApplying || !model.displayMatch(for: layout).isApplicable)
                            Divider()
                            layoutActions(for: layout)
                        }
                    }
                    // Reordering a filtered list would move the wrong rows.
                    .onMove(perform: isSearching ? nil : { model.move(fromOffsets: $0, toOffset: $1) })
                }
            }
            if !sections.isEmpty {
                Section(L("settings.title")) {
                    ForEach(sections, id: \.self) { section in
                        Label {
                            Text(section.title)
                        } icon: {
                            SettingsIconTile(section: section)
                        }
                        .tag(SidebarDestination.settings(section))
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if isSearching && layouts.isEmpty && sections.isEmpty {
                Text(L("sidebar.noResults"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarFooter
        }
    }

    private var sidebarFooter: some View {
        Button {
            showingNewLayout = true
        } label: {
            Label(L("menu.saveCurrent"), systemImage: "plus.circle")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .help(L("menu.saveCurrent"))
    }

    private func status(of layout: SavedWorkspaceLayout) -> LayoutStatusSummary {
        LayoutStatusSummary(
            applicationCount: layout.applications.count,
            requiredDisplayCount: layout.requiredDisplayCount,
            match: model.displayMatch(for: layout)
        )
    }

    /// Rename, duplicate, replace, export and delete; shared by the toolbar's
    /// ⋯ menu and the sidebar's context menu.
    @ViewBuilder
    private func layoutActions(for layout: SavedWorkspaceLayout) -> some View {
        Button(L("manager.rename")) { renamingID = layout.id }
        Button(L("manager.duplicate")) { model.duplicate(id: layout.id) }
        Button(L("detail.replaceWithWindows")) { replacingID = layout.id }
            .disabled(model.isApplying)
        Button(L("manager.export")) { exportLayout(layout) }
        Divider()
        Button(L("manager.delete"), role: .destructive) { deletingID = layout.id }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        switch state.selection {
        case let .layout(id):
            if let layout = model.layouts.first(where: { $0.id == id }) {
                if #available(macOS 14, *) {
                    // The title bar already names the layout.
                    LayoutDetailView(layout: layout, showsName: false) { EmptyView() }
                        .id(layout.id)
                        .toolbar { layoutToolbar(for: layout) }
                } else {
                    LayoutDetailView(layout: layout, showsName: true) {
                        HStack(spacing: 12) {
                            moreMenu(for: layout)
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                            applyButton(for: layout)
                                .controlSize(.large)
                                .fixedSize()
                        }
                    }
                    .id(layout.id)
                }
            }
        case let .settings(section):
            SettingsPaneView(section: section)
                .id(section)
        case nil:
            EmptyView()
        }
    }

    /// Apply and the ⋯ menu sit in the title bar, where macOS apps put a
    /// pane's main actions.
    @ToolbarContentBuilder
    private func layoutToolbar(for layout: SavedWorkspaceLayout) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            moreMenu(for: layout)
                .menuIndicator(.hidden)
            applyButton(for: layout)
        }
    }

    private func moreMenu(for layout: SavedWorkspaceLayout) -> some View {
        Menu {
            layoutActions(for: layout)
        } label: {
            Label(L("detail.more"), systemImage: "ellipsis.circle")
        }
        .help(L("detail.more"))
    }

    private func applyButton(for layout: SavedWorkspaceLayout) -> some View {
        let fits = status(of: layout).fitsDisplays
        return Button {
            model.apply(id: layout.id)
        } label: {
            if model.applyingLayoutID == layout.id {
                ProgressView().controlSize(.small)
            } else {
                Label(L("manager.apply"), systemImage: "play.fill")
                    .labelStyle(.titleAndIcon)
            }
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        .disabled(model.isApplying || !fits)
        .help(fits ? "" : L("sidebar.doesNotFit"))
    }

    // MARK: Export

    private func exportLayout(_ layout: SavedWorkspaceLayout) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.desksetType]
        panel.nameFieldStringValue = "\(layout.name).\(LayoutTransfer.fileExtension)"
        if panel.runModal() == .OK, let url = panel.url {
            model.exportLayouts(ids: [layout.id], to: url)
        }
    }

    private static let desksetType = UTType(filenameExtension: LayoutTransfer.fileExtension, conformingTo: .json) ?? .json
}

private struct IdentifiedUUID: Identifiable {
    let id: UUID
}

private struct SidebarRow: View {
    let layout: SavedWorkspaceLayout
    let isApplying: Bool
    let status: LayoutStatusSummary

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .symbolRenderingMode(status.fitsDisplays ? .monochrome : .hierarchical)
                .foregroundStyle(status.fitsDisplays ? .secondary : .tertiary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(layout.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(status.fitsDisplays ? .primary : .secondary)
                Text(subtitle)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(status.fitsDisplays ? .secondary : .tertiary)
            }
            Spacer(minLength: 4)
            if isApplying {
                ProgressView().controlSize(.small)
            } else if let shortcut = layout.shortcut {
                Text(KeyboardLayout.displayString(for: shortcut))
                    .font(.caption.monospaced())
                    .foregroundStyle(status.fitsDisplays ? .secondary : .tertiary)
                    .fixedSize()
            }
        }
        .padding(.vertical, 2)
        .help(status.fitsDisplays ? "" : L("sidebar.doesNotFit"))
        .accessibilityElement(children: .combine)
        .accessibilityHint(status.fitsDisplays ? "" : L("sidebar.doesNotFit"))
    }

    /// A display badge whose shape tells the setup apart at a glance; layouts
    /// that don't fit get a warning badge instead.
    private var icon: String {
        if !status.fitsDisplays {
            return "display.trianglebadge.exclamationmark"
        }
        return status.displayCount > 1 ? "display.2" : "display"
    }

    private var subtitle: String {
        switch status.subtitle {
        case let .contents(applications, displays):
            return L("sidebar.contents", applications, displays)
        case let .needsDisplays(required):
            return L("sidebar.needsDisplays", required)
        }
    }
}

struct PermissionBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.orange)
            Text(L("permission.bannerMessage", AppInfo.name))
                .font(.callout)
            Spacer()
            Button(L("permission.grant")) { model.requestAccessibility() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.12))
    }
}

struct BannerView: View {
    let banner: AppModel.Banner
    let onDismiss: () -> Void
    /// Runs the banner's button; without it the button isn't shown.
    var onAction: ((AppModel.Banner.Action) -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 3) {
                Text(banner.message)
                    .font(.callout)
                ForEach(banner.details, id: \.self) { detail in
                    Text("• " + detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            Spacer()
            if let action = banner.action, let onAction {
                Button(title(for: action)) { onAction(action) }
                    .controlSize(.small)
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(L("banner.dismiss"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(color.opacity(0.10))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func title(for action: AppModel.Banner.Action) -> String {
        switch action {
        case .undo: return L("banner.undo")
        }
    }

    private var icon: String {
        switch banner.kind {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var color: Color {
        switch banner.kind {
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        case .info: return .accentColor
        }
    }
}

// MARK: - Sheets

/// Saves the open windows: as a new layout, or over `replacing`, whose apps
/// start checked and, when not open, keep their saved position.
struct NewLayoutSheet: View {
    var replacing: SavedWorkspaceLayout?
    /// Runs after the layout is saved, e.g. to select it in the sidebar.
    var onSaved: () -> Void = {}
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var snapshot: SavedWorkspaceLayout?
    @State private var selection = ApplicationSelection()
    @State private var saveError: String?

    private var selectedLayout: SavedWorkspaceLayout? {
        guard let snapshot else { return nil }
        if let replacing {
            return replacing.replacingWindows(with: snapshot, selected: selection.included)
        }
        return snapshot.includingApplications(selection.included)
    }

    private var canSave: Bool {
        !model.isApplying
            && (replacing != nil || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && !selection.included.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(replacing.map { L("detail.replaceConfirmTitle", $0.name) } ?? L("new.title"))
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(replacing == nil ? L("new.message") : L("replace.message"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if replacing == nil {
                TextField(L("new.namePlaceholder"), text: $name)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(save)
            }

            if let snapshot {
                if snapshot.applications.isEmpty {
                    Label(L("banner.nothingToSave"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else {
                    applicationSelection(snapshot)
                    Divider()
                    if let selectedLayout {
                        ScrollView {
                            LayoutPreviewView(layout: selectedLayout)
                        }
                        .frame(height: 190)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }

            if let saveError {
                Text(saveError)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            HStack {
                Button(L("new.recapture")) { capture() }
                Spacer()
                Button(L("common.cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(replacing == nil ? L("common.save") : L("detail.replace"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear {
            name = model.store.uniqueName(startingWith: L("new.defaultName"))
            selection = ApplicationSelection(
                preferred: replacing.map { Set($0.applications.map(\.bundleIdentifier)) }
            )
            capture()
        }
    }

    private func applicationSelection(_ snapshot: SavedWorkspaceLayout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("new.applications")).font(.headline)
                Spacer()
                Button(L("new.selectAll")) { selection.selectAll() }
                    .disabled(selection.included == selection.captured)
                Button(L("new.clearSelection")) { selection.clear() }
                    .disabled(selection.included.isEmpty)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(snapshot.applications, id: \.bundleIdentifier) { app in
                        Toggle(app.applicationName, isOn: included(app.bundleIdentifier))
                            .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(CGFloat(snapshot.applications.count) * 24, 120))
        }
    }

    private func capture() {
        let newSnapshot = model.captureCurrent()
        selection.update(captured: Set(newSnapshot.applications.map(\.bundleIdentifier)))
        saveError = nil
        snapshot = newSnapshot
    }

    private func included(_ bundleIdentifier: String) -> Binding<Bool> {
        Binding(
            get: { selection.included.contains(bundleIdentifier) },
            set: { selection.set(bundleIdentifier, included: $0) }
        )
    }

    private func save() {
        guard canSave, let layout = selectedLayout else { return }
        let saved = replacing.map { model.replaceWindows(of: $0.id, with: layout) }
            ?? model.saveNewLayout(name: name, snapshot: layout)
        if saved {
            onSaved()
            dismiss()
        } else {
            saveError = model.banner?.message
        }
    }
}

private struct RenameSheet: View {
    let layoutID: UUID
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("rename.title"))
                .font(.headline)
            TextField(L("new.namePlaceholder"), text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
                .onSubmit(save)
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("manager.rename"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .onAppear {
            name = model.layouts.first { $0.id == layoutID }?.name ?? ""
        }
    }

    private func save() {
        model.rename(id: layoutID, to: name)
        dismiss()
    }
}
