import AppKit
import DesksetCore
import SwiftUI
import UniformTypeIdentifiers

/// The settings panes shown in the main window's detail column when a pane
/// is selected under "Settings" in the sidebar. Each one is a grouped form,
/// as in System Settings.
extension SettingsSection {
    var title: String {
        switch self {
        case .general: L("settings.general")
        case .displays: L("settings.displays")
        case .data: L("settings.data")
        case .permissions: L("settings.permissions")
        case .updates: L("settings.updates")
        case .about: L("settings.about")
        }
    }

    /// Colour of the tile behind the pane's symbol in the sidebar.
    var tint: Color {
        switch self {
        case .general: .gray
        case .displays: .blue
        case .data: .indigo
        case .permissions: .orange
        case .updates: .green
        case .about: .gray
        }
    }
}

/// A white SF Symbol on a small rounded, coloured tile, like the icons in
/// System Settings' sidebar.
struct SettingsIconTile: View {
    let section: SettingsSection
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(section.tint.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: section.symbolName)
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

struct SettingsPaneView: View {
    let section: SettingsSection

    var body: some View {
        Group {
            switch section {
            case .general: GeneralSettings()
            case .displays: DisplaysSettings()
            case .data: DataSettings()
            case .permissions: PermissionsSettings()
            case .updates: UpdatesSettings()
            case .about: AboutSettings()
            }
        }
        .formStyle(.grouped)
    }
}

/// Explanatory text under a section, in the secondary style macOS uses.
private struct SectionFooter: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginItemError = false

    var body: some View {
        Form {
            Section {
                Toggle(L("settings.launchAtLogin"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        // Only user clicks reach here; refreshing the state
                        // on appear never registers/unregisters by itself.
                        loginItemError = !LoginItem.setEnabled(newValue)
                        launchAtLogin = LoginItem.isEnabled
                    }
                ))
                if loginItemError || LoginItem.requiresApproval {
                    HStack {
                        Label(L("settings.loginItemNeedsApproval"), systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(L("settings.openLoginItems")) { SystemSettings.openLoginItems() }
                    }
                }
            }

            Section {
                ForEach(AutomationURL.allCases, id: \.self) { url in
                    AutomationURLRow(
                        url: url.string(scheme: AppInfo.urlScheme, layoutName: model.selectedLayout?.name),
                        detail: url.detail
                    )
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.automation"))
                    Text(L("settings.automationHelp"))
                        .font(.subheadline)
                        .fontWeight(.regular)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear { launchAtLogin = LoginItem.isEnabled }
    }
}

private extension AutomationURL {
    var detail: String {
        switch self {
        case .apply: L("settings.automationApply")
        case .applyMatching: L("settings.automationApplyMatching")
        case .undo: L("settings.automationUndo")
        case .save: L("settings.automationSave")
        }
    }
}

/// A selectable URL with a one-click copy button.
private struct AutomationURLRow: View {
    let url: String
    let detail: String
    @State private var copied = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: url)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.borderless)
            .help(L("settings.copyURL"))
            .accessibilityLabel(L("settings.copyURL"))
        }
    }

    private func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(url, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
    }
}

// MARK: - Displays

private struct DisplaysSettings: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                LabeledContent(L("settings.matchingShortcut")) {
                    ShortcutRecorder(shortcut: model.matchingShortcut) { combo in
                        model.setMatchingShortcut(combo)
                    }
                }
                if model.matchingShortcutConflict {
                    Label(L("shortcut.takenBySystem"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text(L("settings.matching"))
            } footer: {
                SectionFooter(L("settings.matchingHelp"))
            }

            Section {
                Toggle(L("settings.autoApplyOnDisplayChange"), isOn: $model.autoApplyOnDisplayChange)
            } footer: {
                SectionFooter(L("settings.autoApplyOnDisplayChangeHelp"))
            }
        }
    }
}

// MARK: - Data

private struct DataSettings: View {
    @EnvironmentObject private var model: AppModel
    @State private var backups: [SavedLayoutStore.Backup] = []
    @State private var pendingRestore: SavedLayoutStore.Backup?
    @State private var feedback: Feedback?

    var body: some View {
        Form {
            Section {
                LabeledContent(L("settings.importRow")) {
                    Button(L("manager.import")) { importLayouts() }
                }
                LabeledContent(L("settings.exportRow")) {
                    Button(L("manager.exportAll")) { exportLayouts() }
                        .disabled(model.layouts.isEmpty)
                }
                LabeledContent(L("settings.layoutsFile")) {
                    Button(L("settings.showInFinder")) {
                        NSWorkspace.shared.activateFileViewerSelecting([model.store.fileURL])
                    }
                }
                feedbackRow(for: .transfer)
            } header: {
                Text(L("manager.importExport"))
            } footer: {
                SectionFooter(L("settings.dataHelp"))
            }

            Section {
                LabeledContent(L("settings.restoreRow")) {
                    Menu(L("settings.restoreBackup")) {
                        ForEach(backups) { backup in
                            Button(L("settings.backupItem", backup.localizedDate, backup.layoutCount)) {
                                pendingRestore = backup
                            }
                        }
                    }
                    .fixedSize()
                    .disabled(backups.isEmpty)
                }
                LabeledContent(L("settings.backupsFolder")) {
                    Button(L("settings.showBackups")) { showBackups() }
                        .disabled(backups.isEmpty)
                }
                feedbackRow(for: .backups)
            } header: {
                Text(L("settings.backups"))
            } footer: {
                SectionFooter(L("settings.backupsHelp"))
            }

            Section {
                LabeledContent(L("settings.diagnostics")) {
                    Button(L("settings.copyDiagnostics")) { copyDiagnostics() }
                }
                feedbackRow(for: .support)
            } header: {
                Text(L("settings.support"))
            } footer: {
                SectionFooter(L("settings.diagnosticsHelp"))
            }
        }
        .onAppear { backups = model.availableBackups() }
        .onReceive(model.$layouts) { _ in backups = model.availableBackups() }
        .confirmationDialog(
            L("settings.restoreConfirmTitle"),
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }
            ),
            presenting: pendingRestore
        ) { backup in
            Button(L("settings.restoreConfirm"), role: .destructive) {
                if model.restoreBackup(backup) {
                    flash(L("banner.backupRestored", backup.localizedDate), in: .backups)
                } else {
                    flash(model.banner?.message ?? L("error.generic"), in: .backups, isError: true)
                }
                backups = model.availableBackups()
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { backup in
            Text(L("settings.restoreConfirmMessage", backup.localizedDate, backup.layoutCount))
        }
    }

    @ViewBuilder
    private func feedbackRow(for area: Feedback.Area) -> some View {
        if let feedback, feedback.area == area {
            Label(
                feedback.text,
                systemImage: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
            )
            .foregroundStyle(feedback.isError ? .orange : .green)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func importLayouts() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.transferTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = L("manager.importMessage")
        if panel.runModal() == .OK, let url = panel.url {
            model.importLayouts(from: url)
            flashBanner(in: .transfer)
        }
    }

    private func exportLayouts() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.desksetType]
        panel.nameFieldStringValue = "\(L("manager.exportDefaultName", AppInfo.name)).\(LayoutTransfer.fileExtension)"
        if panel.runModal() == .OK, let url = panel.url {
            model.exportLayouts(ids: nil, to: url)
            flashBanner(in: .transfer)
        }
    }

    private func showBackups() {
        let folder = model.store.backupsDirectoryURL
        if FileManager.default.fileExists(atPath: folder.path) {
            NSWorkspace.shared.open(folder)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([model.store.fileURL])
        }
    }

    private func copyDiagnostics() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(model.diagnosticReport(), forType: .string)
        flash(L("settings.diagnosticsCopied"), in: .support)
    }

    /// Repeats the model's banner next to the buttons that caused it.
    private func flashBanner(in area: Feedback.Area) {
        guard let banner = model.banner else { return }
        flash(banner.message, in: area, isError: banner.kind == .error)
    }

    /// Shows a short message under the buttons, then hides it.
    private func flash(_ text: String, in area: Feedback.Area, isError: Bool = false) {
        let message = Feedback(area: area, text: text, isError: isError)
        feedback = message
        DispatchQueue.main.asyncAfter(deadline: .now() + (isError ? 6 : 3)) {
            if feedback == message {
                feedback = nil
            }
        }
    }

    private struct Feedback: Equatable {
        enum Area { case transfer, backups, support }

        let id = UUID()
        let area: Area
        let text: String
        let isError: Bool
    }

    private static let desksetType = UTType(filenameExtension: LayoutTransfer.fileExtension, conformingTo: .json) ?? .json
    private static let transferTypes: [UTType] = [desksetType, .json]
}

// MARK: - Permissions

private struct PermissionsSettings: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                RequirementRow(
                    title: L("requirement.accessibility"),
                    detail: L("requirement.accessibilityDetail", AppInfo.name),
                    isMet: model.isTrusted,
                    actionTitle: L("permission.grant"),
                    action: model.requestAccessibility
                )
                RequirementRow(
                    title: L("requirement.separateSpaces"),
                    detail: L("requirement.separateSpacesDetail"),
                    isMet: !model.unmetRequirements.contains(.separateSpacesPerDisplay),
                    actionTitle: L("requirement.openSettings"),
                    action: SystemSettings.openDesktopAndDock
                )
                RequirementRow(
                    title: L("requirement.fixedOrder"),
                    detail: L("requirement.fixedOrderDetail"),
                    isMet: !model.unmetRequirements.contains(.fixedSpaceOrder),
                    actionTitle: L("requirement.openSettings"),
                    action: SystemSettings.openDesktopAndDock
                )
            } footer: {
                HStack {
                    Spacer()
                    Button(L("requirement.recheck")) { model.refreshEnvironment() }
                }
            }
        }
        .onAppear { model.refreshEnvironment() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshEnvironment()
        }
    }
}

struct RequirementRow: View {
    let title: String
    let detail: String
    let isMet: Bool
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(isMet ? .green : .orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !isMet {
                Button(actionTitle, action: action)
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Updates

private struct UpdatesSettings: View {
    @EnvironmentObject private var updater: Updater

    var body: some View {
        Form {
            Section {
                LabeledContent(L("settings.version"), value: "\(AppInfo.version) (\(AppInfo.build))")
                if updater.isAvailable {
                    Toggle(L("settings.autoUpdate"), isOn: Binding(
                        get: { updater.automaticallyChecks },
                        set: { updater.automaticallyChecks = $0 }
                    ))
                    LabeledContent {
                        Button(L("menu.checkForUpdates")) { updater.checkForUpdates() }
                    } label: {
                        EmptyView()
                    }
                } else if let website = AppInfo.websiteURL {
                    LabeledContent {
                        Link(L("about.website"), destination: website)
                    } label: {
                        EmptyView()
                    }
                }
            } footer: {
                if !updater.isAvailable {
                    SectionFooter(L("settings.updatesManual"))
                }
            }
        }
    }
}

// MARK: - About

private struct AboutSettings: View {
    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 80, height: 80)
                        .accessibilityHidden(true)
                    Text(AppInfo.name)
                        .font(.title2.weight(.semibold))
                    Text(L("about.version", AppInfo.version, AppInfo.build))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text(L("about.tagline"))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }

            Section {
                Label {
                    Text(L("about.privacy"))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.secondary)
                }
                if let website = AppInfo.websiteURL {
                    LabeledContent(L("about.website")) {
                        Link(website.host ?? website.absoluteString, destination: website)
                    }
                }
                if let donation = AppInfo.donationURL {
                    LabeledContent(L("about.supportDevelopment")) {
                        Link(destination: donation) {
                            Label(L("menu.donate"), systemImage: "cup.and.saucer.fill")
                        }
                    }
                }
            } footer: {
                SectionFooter(L("about.acknowledgements"))
            }
        }
    }
}
