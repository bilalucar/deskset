import AppKit
import DesksetCore
import OSLog

/// Single source of truth for the UI: owns the store, the layout engine,
/// global shortcuts and permission state.
@MainActor
final class AppModel: ObservableObject {
    struct Banner: Equatable {
        enum Kind { case success, warning, error, info }
        /// A button offered next to the message.
        enum Action: Equatable { case undo }

        let kind: Kind
        let message: String
        var details: [String] = []
        var action: Action?
    }

    @Published private(set) var layouts: [SavedWorkspaceLayout] = []
    @Published var selectedLayoutID: UUID?
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    @Published private(set) var isApplying = false
    @Published private(set) var applyingLayoutID: UUID?
    @Published private(set) var unmetRequirements: [SystemRequirement] = []
    @Published private(set) var shortcutConflicts: Set<UUID> = []
    /// Displays connected now, left to right; layouts are matched against it.
    @Published private(set) var connectedDisplays: [ConnectedDisplay] = []
    /// Global shortcut that applies the layout fitting the current displays.
    @Published private(set) var matchingShortcut: KeyCombo?
    @Published var banner: Banner?
    /// Apply the matching layout by itself when displays are connected or
    /// disconnected. Off by default.
    @Published var autoApplyOnDisplayChange: Bool {
        didSet {
            UserDefaults.standard.set(autoApplyOnDisplayChange, forKey: Self.autoApplyKey)
            autoApplyTask?.cancel()
            autoApplyTask = nil
            autoApplyBaseline = connectedDisplays
        }
    }
    /// The windows from right before the last apply, kept in memory only.
    @Published private(set) var undoHistory = UndoSnapshotHistory()

    /// Set by the menu to ask the main window to open its "new layout" sheet.
    @Published var pendingNewLayoutRequest = false

    let store: SavedLayoutStore
    private let applier = LayoutApplier()
    private let capture = LayoutCaptureService()
    private let accessibility = AccessibilityController()
    private let screenProvider = ScreenProvider()
    private var screenObserver: NSObjectProtocol?
    private var hotKeys: HotKeyCenter?
    private var permissionFlow = AccessibilityPermissionFlow()
    private var pendingApplyID: UUID?
    private var pendingApplyDate: Date?
    private var permissionTimer: Timer?
    private var hotKeysSuspended = false
    /// Displays the last auto-apply check accepted; changes are measured
    /// against it.
    private var autoApplyBaseline: [ConnectedDisplay]?
    private var lastDisplayChange = Date.distantPast
    private var lastAutoApply: AutoApplyRecord?
    private var autoApplyTask: Task<Void, Never>?
    private let logger = Logger(subsystem: AppInfo.bundleIdentifier, category: "model")

    /// Called after every apply so the status menu can reflect the result.
    var onStatusChange: ((String) -> Void)?

    init(store: SavedLayoutStore = SavedLayoutStore()) {
        self.store = store
        autoApplyOnDisplayChange = UserDefaults.standard.bool(forKey: Self.autoApplyKey)
        hotKeys = HotKeyCenter { [weak self] owner in
            if owner == Self.matchingShortcutOwner {
                self?.applyMatching()
            } else {
                self?.apply(id: owner)
            }
        }
        matchingShortcut = UserDefaults.standard.data(forKey: Self.matchingShortcutKey)
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) }
        migrateLegacyShortcutIfNeeded()
        reload()
        refreshEnvironment()
        // Launching is not a display change: whatever is connected now is
        // the starting point.
        autoApplyBaseline = connectedDisplays
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDisplays()
                self?.displayParametersChanged()
            }
        }

        if let corrupt = store.recoveredCorruptFileURL {
            banner = Banner(
                kind: .warning,
                message: L("banner.corruptRecovered"),
                details: [corrupt.path]
            )
        }
    }

    var selectedLayout: SavedWorkspaceLayout? {
        selectedLayoutID.flatMap { id in layouts.first { $0.id == id } } ?? layouts.first
    }

    var statusText: String {
        if isApplying {
            return L("status.applying")
        }
        if !isTrusted {
            return L("status.needsAccessibility")
        }
        if layouts.isEmpty {
            return L("status.noLayouts")
        }
        return L("status.ready")
    }

    // MARK: - Environment

    func refreshEnvironment() {
        refreshDisplays()
        let trusted = accessibility.isTrusted
        if trusted != isTrusted {
            isTrusted = trusted
        }
        unmetRequirements = SystemSettings.unmetRequirements()
        if !trusted {
            startPermissionWatcher()
        }
    }

    /// Shows the system prompt the first time; afterwards macOS no longer
    /// prompts, so open the Accessibility pane directly.
    func requestAccessibility() {
        guard !accessibility.isTrusted else {
            refreshEnvironment()
            return
        }
        if UserDefaults.standard.bool(forKey: Self.didPromptKey) {
            SystemSettings.openAccessibilityPrivacy()
        } else {
            UserDefaults.standard.set(true, forKey: Self.didPromptKey)
            accessibility.requestPermission()
        }
        startPermissionWatcher()
    }

    private static let didPromptKey = "didShowAccessibilityPrompt"

    private func refreshDisplays() {
        let displays = screenProvider.connectedDisplays()
        if displays != connectedDisplays {
            connectedDisplays = displays
        }
    }

    // MARK: - Auto-apply on display change

    private static let autoApplyKey = "autoApplyOnDisplayChange"

    /// macOS posts this several times while monitors wake; each one restarts
    /// the wait so the check runs once the displays have settled.
    private func displayParametersChanged() {
        guard autoApplyOnDisplayChange else {
            autoApplyBaseline = connectedDisplays
            return
        }
        lastDisplayChange = Date()
        scheduleAutoApplyCheck(after: DisplayChangeAutoApply.settleDelay)
    }

    private func scheduleAutoApplyCheck(after delay: TimeInterval) {
        autoApplyTask?.cancel()
        autoApplyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.checkAutoApply()
        }
    }

    private func checkAutoApply() {
        autoApplyTask = nil
        refreshDisplays()
        let now = Date()
        let decision = DisplayChangeAutoApply.decide(.init(
            isEnabled: autoApplyOnDisplayChange,
            previousDisplays: autoApplyBaseline,
            currentDisplays: connectedDisplays,
            // Only the layout saved for exactly these monitors; a looser
            // match (a projector at a hotel) is left to the manual shortcut.
            matchingLayoutID: matchingLayout.flatMap { displayMatch(for: $0) == .exact ? $0.id : nil },
            lastAutoApply: lastAutoApply,
            lastDisplayChange: lastDisplayChange,
            now: now,
            isApplying: isApplying,
            isTrusted: accessibility.isTrusted
        ))
        if decision.acceptsCurrentDisplays {
            autoApplyBaseline = connectedDisplays
        }
        switch decision {
        case let .apply(layoutID):
            lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature(connectedDisplays),
                layoutID: layoutID,
                date: now
            )
            logger.info("Displays changed; applying matching layout")
            apply(id: layoutID, afterDisplayChange: true)
        case let .skip(.notSettled(remaining)):
            scheduleAutoApplyCheck(after: remaining)
        case .skip(.applying):
            scheduleAutoApplyCheck(after: DisplayChangeAutoApply.settleDelay)
        case let .skip(reason):
            logger.debug("Not auto-applying: \(String(describing: reason), privacy: .public)")
        }
    }

    private func handle(_ action: AccessibilityPermissionAction) {
        switch action {
        case .ready:
            stopPermissionWatcher()
        case .requestPermission:
            accessibility.requestPermission()
            startPermissionWatcher()
        case .waitForPermission:
            startPermissionWatcher()
            SystemSettings.openAccessibilityPrivacy()
        case .applyLayout:
            stopPermissionWatcher()
            // Only honour a request made in the last two minutes; a grant
            // hours later shouldn't suddenly rearrange the screen.
            if let id = pendingApplyID,
               let date = pendingApplyDate,
               Date().timeIntervalSince(date) < 120 {
                performApply(id: id)
            }
            pendingApplyID = nil
            pendingApplyDate = nil
        }
    }

    private func startPermissionWatcher() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let trusted = self.accessibility.isTrusted
                if trusted != self.isTrusted {
                    self.isTrusted = trusted
                    self.onStatusChange?(self.statusText)
                }
                let action = self.permissionFlow.trustChanged(isTrusted: trusted)
                if action != .waitForPermission {
                    self.handle(action)
                }
            }
        }
    }

    private func stopPermissionWatcher() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    // MARK: - Applying

    func applySelected() {
        guard let id = selectedLayout?.id else {
            banner = Banner(kind: .info, message: L("banner.saveFirst"))
            return
        }
        apply(id: id)
    }

    func displayMatch(for layout: SavedWorkspaceLayout) -> DisplayMatch {
        layout.displayMatch(for: connectedDisplays)
    }

    /// The layout that fits the displays connected now, if any.
    var matchingLayout: SavedWorkspaceLayout? {
        SavedWorkspaceLayout.bestMatch(in: layouts, for: connectedDisplays)
    }

    func applyMatching() {
        refreshDisplays()
        guard let layout = matchingLayout else {
            NSSound.beep()
            banner = Banner(
                kind: .warning,
                message: L("banner.noMatchingLayout", connectedDisplays.count)
            )
            onStatusChange?(L("status.noMatchingLayout"))
            return
        }
        apply(id: layout.id)
    }

    func apply(id: UUID) {
        apply(id: id, afterDisplayChange: false)
    }

    private func apply(id: UUID, afterDisplayChange: Bool) {
        guard !isApplying else { return }
        guard let layout = store.layout(id: id) else { return }
        if !afterDisplayChange {
            // An automatic apply shouldn't move the selection under the user.
            selectedLayoutID = id
            try? store.select(id: id)
        }
        guard refuseIfDisplaysDiffer(layout) == false else { return }

        let action = permissionFlow.layoutRequested(isTrusted: accessibility.isTrusted)
        if action == .applyLayout {
            performApply(id: id, afterDisplayChange: afterDisplayChange)
        } else {
            pendingApplyID = id
            pendingApplyDate = Date()
            banner = Banner(kind: .warning, message: L("banner.grantAccessibilityToApply"))
            handle(action)
        }
    }

    func apply(named name: String) {
        if let layout = store.layout(named: name) {
            apply(id: layout.id)
        } else {
            logger.error("URL asked for unknown layout \(name, privacy: .public)")
        }
    }

    /// A layout saved for other displays would spread windows and desktops
    /// over the wrong screens, so it is not applied at all.
    private func refuseIfDisplaysDiffer(_ layout: SavedWorkspaceLayout) -> Bool {
        refreshDisplays()
        guard case let .mismatch(required, connected) = displayMatch(for: layout) else {
            return false
        }
        logger.info("Not applying \(layout.name, privacy: .public): needs \(required) displays, \(connected) connected")
        NSSound.beep()
        banner = Banner(
            kind: .warning,
            message: L("banner.displayMismatch", layout.name, required, connected)
        )
        onStatusChange?(L("status.displayMismatch", layout.name))
        return true
    }

    private func performApply(id: UUID, afterDisplayChange: Bool = false) {
        guard !isApplying else { return }
        guard let layout = store.layout(id: id) else { return }
        guard refuseIfDisplaysDiffer(layout) == false else { return }
        // Undo restores the apps this apply can move, leaving other windows alone.
        let affectedApps = Set(layout.applications.map(\.bundleIdentifier))
        let beforeApply = capture.capture().includingApplications(affectedApps)
        undoHistory.record(beforeApply, beforeApplying: layout.name)
        isApplying = true
        applyingLayoutID = id
        banner = Banner(kind: .info, message: L("banner.applying", layout.name))
        onStatusChange?(statusText)

        applier.apply(layout) { [weak self] problems in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isApplying = false
                self.applyingLayoutID = nil
                let undo: Banner.Action? = self.undoAvailability.isAvailable ? .undo : nil
                if problems.isEmpty, afterDisplayChange {
                    self.banner = Banner(
                        kind: .success,
                        message: L("banner.autoApplied", layout.name),
                        action: undo
                    )
                    self.onStatusChange?(L("status.autoApplied", layout.name))
                } else if problems.isEmpty {
                    self.banner = Banner(
                        kind: .success,
                        message: L("banner.applied", layout.name),
                        action: undo
                    )
                    self.onStatusChange?(L("status.applied", layout.name))
                } else {
                    self.banner = Banner(
                        kind: .warning,
                        message: L("banner.appliedWithProblems", layout.name),
                        details: problems.map(\.localizedDescription),
                        action: undo
                    )
                    self.onStatusChange?(L("status.appliedWithProblems", problems.count))
                }
            }
        }
    }

    // MARK: - Undo

    var undoAvailability: UndoAvailability {
        undoHistory.availability(for: connectedDisplays)
    }

    /// Puts windows back where they were before the last apply. The snapshot
    /// is used up, so undoing twice doesn't flip back and forth.
    func undoLastApply() {
        guard !isApplying else { return }
        refreshDisplays()
        let availability = undoAvailability
        guard availability.isAvailable, let name = availability.layoutName else {
            NSSound.beep()
            banner = Banner(kind: .warning, message: Self.undoUnavailableMessage(availability))
            return
        }
        guard accessibility.isTrusted else {
            requestAccessibility()
            return
        }
        guard let snapshot = undoHistory.takeForUndo(for: connectedDisplays) else { return }

        isApplying = true
        banner = Banner(kind: .info, message: L("banner.undoing", name))
        onStatusChange?(statusText)

        applier.apply(snapshot) { [weak self] problems in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isApplying = false
                if problems.isEmpty {
                    self.banner = Banner(kind: .success, message: L("banner.undone", name))
                    self.onStatusChange?(L("status.undone", name))
                } else {
                    self.banner = Banner(
                        kind: .warning,
                        message: L("banner.undoneWithProblems", name),
                        details: problems.map(\.localizedDescription)
                    )
                    self.onStatusChange?(L("status.undoneWithProblems", problems.count))
                }
            }
        }
    }

    /// Why "Undo" can't run; also the menu item's tooltip.
    static func undoUnavailableMessage(_ availability: UndoAvailability) -> String {
        switch availability {
        case .available, .nothingToUndo:
            return L("banner.nothingToUndo")
        case .expired:
            return L("banner.undoExpired", Int(UndoSnapshotHistory.defaultLifetime / 60))
        case let .displaysChanged(name):
            return L("banner.undoDisplaysChanged", name)
        }
    }

    // MARK: - Capturing

    /// Captures the current windows without saving, for previews.
    func captureCurrent() -> SavedWorkspaceLayout {
        capture.capture()
    }

    @discardableResult
    func saveNewLayout(name: String, snapshot: SavedWorkspaceLayout) -> Bool {
        // Windows are mid-move while a layout is applied.
        guard !isApplying else { return false }
        guard !snapshot.applications.isEmpty else {
            banner = Banner(kind: .error, message: L("banner.nothingToSave"))
            return false
        }
        do {
            let layout = try store.create(name: name, from: snapshot)
            reload(selecting: layout.id)
            banner = Banner(kind: .success, message: L("banner.saved", layout.name))
            return true
        } catch {
            banner = Banner(kind: .error, message: describe(error))
            return false
        }
    }

    /// Saves `replacement`, built in the save sheet from the layout and a
    /// fresh capture, over the layout with this id.
    @discardableResult
    func replaceWindows(of id: UUID, with replacement: SavedWorkspaceLayout) -> Bool {
        // Windows are mid-move while a layout is applied.
        guard !isApplying else { return false }
        guard !replacement.applications.isEmpty else {
            banner = Banner(kind: .error, message: L("banner.nothingToSave"))
            return false
        }
        do {
            let layout = try store.update(id: id, from: replacement)
            reload(selecting: layout.id)
            banner = Banner(kind: .success, message: L("banner.updated", layout.name))
            return true
        } catch {
            banner = Banner(kind: .error, message: describe(error))
            return false
        }
    }

    // MARK: - Editing

    func rename(id: UUID, to name: String) {
        perform { try store.rename(id: id, to: name) }
    }

    func duplicate(id: UUID) {
        perform {
            let copy = try store.duplicate(id: id, copySuffix: L("layout.copySuffix"))
            selectedLayoutID = copy.id
        }
    }

    func delete(id: UUID) {
        perform { try store.delete(id: id) }
        selectedLayoutID = store.selectedLayout?.id
    }

    func removeApplication(bundleIdentifier: String, from id: UUID) {
        perform { try store.removeApplication(bundleIdentifier: bundleIdentifier, from: id) }
    }

    func setLaunchIfNeeded(_ launchIfNeeded: Bool, bundleIdentifier: String, in id: UUID) {
        perform {
            try store.setLaunchIfNeeded(launchIfNeeded, bundleIdentifier: bundleIdentifier, in: id)
        }
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        perform { try store.move(fromOffsets: source, toOffset: destination) }
    }

    func select(id: UUID?) {
        selectedLayoutID = id
        if let id {
            try? store.select(id: id)
        }
    }

    /// Returns an error message when the shortcut can't be used.
    @discardableResult
    func setShortcut(_ combo: KeyCombo?, for id: UUID) -> String? {
        if let combo, !combo.isValidGlobalShortcut {
            return L("shortcut.invalid")
        }
        if let combo, combo == matchingShortcut {
            return L("shortcut.usedByMatching")
        }
        do {
            try store.setShortcut(combo, for: id)
            reload()
            if shortcutConflicts.contains(id) {
                return L("shortcut.takenBySystem")
            }
            return nil
        } catch {
            return describe(error)
        }
    }

    /// Returns an error message when the shortcut can't be used.
    @discardableResult
    func setMatchingShortcut(_ combo: KeyCombo?) -> String? {
        if let combo {
            guard combo.isValidGlobalShortcut else { return L("shortcut.invalid") }
            if let owner = layouts.first(where: { $0.shortcut == combo }) {
                return L("shortcut.usedBy", owner.name)
            }
            UserDefaults.standard.set(try? JSONEncoder().encode(combo), forKey: Self.matchingShortcutKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.matchingShortcutKey)
        }
        matchingShortcut = combo
        registerHotKeys()
        return shortcutConflicts.contains(Self.matchingShortcutOwner)
            ? L("shortcut.takenBySystem")
            : nil
    }

    var matchingShortcutConflict: Bool {
        shortcutConflicts.contains(Self.matchingShortcutOwner)
    }

    private static let matchingShortcutKey = "matchingLayoutShortcut"
    /// Hot key owner for "apply the matching layout"; never a layout ID.
    private static let matchingShortcutOwner = UUID(uuidString: "00000000-0000-0000-0000-00000000D15B")!

    // MARK: - Import / export

    func exportLayouts(ids: [UUID]?, to url: URL) {
        do {
            try store.exportData(ids: ids).write(to: url, options: .atomic)
            banner = Banner(kind: .success, message: L("banner.exported", ids?.count ?? layouts.count))
        } catch {
            banner = Banner(kind: .error, message: L("banner.exportFailed"))
        }
    }

    func importLayouts(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let result = try store.importData(data)
            reload(selecting: result.importedIDs.first)
            var details: [String] = []
            if result.droppedShortcuts > 0 {
                details.append(L("banner.importDroppedShortcuts", result.droppedShortcuts))
            }
            banner = Banner(
                kind: .success,
                message: L("banner.imported", result.importedIDs.count),
                details: details
            )
        } catch {
            banner = Banner(kind: .error, message: describe(error))
        }
    }

    // MARK: - Backups

    func availableBackups() -> [SavedLayoutStore.Backup] {
        store.availableBackups()
    }

    @discardableResult
    func restoreBackup(_ backup: SavedLayoutStore.Backup) -> Bool {
        do {
            try store.restoreBackup(backup)
            reload(selecting: store.selectedLayout?.id)
            banner = Banner(kind: .success, message: L("banner.backupRestored", backup.localizedDate))
            return true
        } catch {
            banner = Banner(kind: .error, message: describe(error))
            return false
        }
    }

    // MARK: - Diagnostics

    /// Plain-text report for support requests. Contains no layout names,
    /// app names or display identifiers; nothing is sent anywhere.
    func diagnosticReport() -> String {
        refreshEnvironment()
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        let displays = screenProvider.screensFromLeftToRight().map {
            DiagnosticInfo.Display(
                identifier: $0.displayIdentifier,
                width: Int($0.fullFrame.width.rounded()),
                height: Int($0.fullFrame.height.rounded()),
                scale: Double($0.scale),
                isBuiltIn: $0.isBuiltIn,
                isMain: $0.isMain
            )
        }
        return DiagnosticReport.make(DiagnosticInfo(
            generatedAt: Date(),
            appVersion: AppInfo.version,
            appBuild: AppInfo.build,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: architecture,
            accessibilityTrusted: isTrusted,
            unmetRequirements: unmetRequirements,
            privateSpacesAPIAvailable: SkyLightSpaces().isAvailable,
            displays: displays,
            layouts: store.layouts,
            backupCount: store.availableBackups().count
        ))
    }

    // MARK: - Shortcuts

    /// Pauses global shortcuts while the recorder is listening, so pressing
    /// an existing combination records it instead of applying a layout.
    func setHotKeysSuspended(_ suspended: Bool) {
        hotKeysSuspended = suspended
        registerHotKeys()
    }

    private func registerHotKeys() {
        guard let hotKeys else { return }
        if hotKeysSuspended {
            hotKeys.unregisterAll()
            return
        }
        var bindings = layouts.compactMap { layout in
            layout.shortcut
                .flatMap { $0.isValidGlobalShortcut ? $0 : nil }
                .map { (owner: layout.id, combo: $0) }
        }
        if let matchingShortcut, matchingShortcut.isValidGlobalShortcut,
           !bindings.contains(where: { $0.combo == matchingShortcut }) {
            bindings.append((owner: Self.matchingShortcutOwner, combo: matchingShortcut))
        }
        shortcutConflicts = hotKeys.register(bindings)
    }

    /// Pre-release builds used a fixed ⌃⌥⌘W for the selected layout; keep
    /// that muscle memory by binding it to the selected layout once.
    private func migrateLegacyShortcutIfNeeded() {
        guard store.didMigrateLegacyFile,
              store.layouts.allSatisfy({ $0.shortcut == nil }),
              let selected = store.selectedLayout
        else {
            return
        }
        let legacy = KeyCombo(
            keyCode: 13,
            modifiers: KeyCombo.Modifier.control | KeyCombo.Modifier.option | KeyCombo.Modifier.command
        )
        try? store.setShortcut(legacy, for: selected.id)
    }

    // MARK: - Helpers

    private func reload(selecting id: UUID? = nil) {
        layouts = store.layouts
        if let id {
            selectedLayoutID = id
        } else if selectedLayoutID == nil || !layouts.contains(where: { $0.id == selectedLayoutID }) {
            selectedLayoutID = store.selectedLayout?.id
        }
        registerHotKeys()
        onStatusChange?(statusText)
    }

    private func perform(_ body: () throws -> Void) {
        do {
            try body()
        } catch {
            banner = Banner(kind: .error, message: describe(error))
        }
        reload()
    }

    private func describe(_ error: Error) -> String {
        switch error {
        case SavedLayoutStore.StoreError.emptyName:
            return L("error.emptyName")
        case SavedLayoutStore.StoreError.duplicateName:
            return L("error.duplicateName")
        case let SavedLayoutStore.StoreError.shortcutInUse(name):
            return L("shortcut.usedBy", name)
        case SavedLayoutStore.StoreError.layoutNotFound:
            return L("error.layoutNotFound")
        case SavedLayoutStore.StoreError.applicationNotFound:
            return L("error.applicationNotFound")
        case SavedLayoutStore.StoreError.lastApplication:
            return L("error.lastApplication")
        case SavedLayoutStore.StoreError.backupUnreadable:
            return L("error.backupUnreadable")
        case LayoutTransfer.TransferError.unrecognizedFile:
            return L("error.importUnrecognized")
        case LayoutTransfer.TransferError.unsupportedVersion:
            return L("error.importNewerVersion")
        case LayoutTransfer.TransferError.empty:
            return L("error.importEmpty")
        default:
            logger.error("Unexpected error: \(error.localizedDescription, privacy: .public)")
            return L("error.generic")
        }
    }
}

extension SavedLayoutStore.Backup {
    /// "25 Nov 2026 at 10:30" in the user's locale and time zone.
    var localizedDate: String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
