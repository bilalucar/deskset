import Foundation
import OSLog

/// Persists the layout library as JSON and enforces library-level rules
/// (non-empty names, unique shortcuts). All mutations persist immediately.
public final class SavedLayoutStore {
    public private(set) var library: SavedLayoutLibrary
    public let fileURL: URL
    /// Set when the file on disk couldn't be read and was moved aside.
    public private(set) var recoveredCorruptFileURL: URL?
    /// True when this launch copied data from a pre-release build's location.
    public private(set) var didMigrateLegacyFile = false
    /// Rolling copies of earlier versions of the file, next to it.
    public let backupsDirectoryURL: URL
    private let backupPolicy: BackupPolicy
    private let now: () -> Date
    private let logger = Logger(subsystem: "Deskset", category: "store")

    public init(
        fileURL: URL? = nil,
        legacyFileURLs: [URL]? = nil,
        backupPolicy: BackupPolicy = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        backupsDirectoryURL = self.fileURL.deletingLastPathComponent()
            .appendingPathComponent(Self.backupsFolderName, isDirectory: true)
        self.backupPolicy = backupPolicy
        self.now = now
        library = SavedLayoutLibrary()

        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: self.fileURL.path) {
            let candidates = legacyFileURLs ?? (fileURL == nil ? Self.legacyFileURLs() : [])
            if let legacy = candidates.first(where: { fileManager.fileExists(atPath: $0.path) }) {
                try? fileManager.createDirectory(
                    at: self.fileURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                didMigrateLegacyFile = (try? fileManager.copyItem(at: legacy, to: self.fileURL)) != nil
            }
        }

        guard let data = try? Data(contentsOf: self.fileURL) else {
            return
        }

        do {
            library = try Self.decoder().decode(SavedLayoutLibrary.self, from: data)
            normalizeSelection()
        } catch {
            let backup = self.fileURL.deletingPathExtension()
                .appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? fileManager.moveItem(at: self.fileURL, to: backup)
            recoveredCorruptFileURL = backup
        }
    }

    public var layouts: [SavedWorkspaceLayout] { library.layouts }

    public var selectedLayout: SavedWorkspaceLayout? {
        guard let selectedLayoutID = library.selectedLayoutID else {
            return library.layouts.first
        }

        return layout(id: selectedLayoutID) ?? library.layouts.first
    }

    public func layout(id: UUID) -> SavedWorkspaceLayout? {
        library.layouts.first { $0.id == id }
    }

    public func layout(named name: String) -> SavedWorkspaceLayout? {
        library.layouts.first {
            $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
    }

    // MARK: - Mutations

    @discardableResult
    public func create(
        name: String,
        from snapshot: SavedWorkspaceLayout
    ) throws -> SavedWorkspaceLayout {
        let layout = SavedWorkspaceLayout(
            name: uniqueName(startingWith: try Self.validatedName(name)),
            applications: snapshot.applications,
            activeSpaces: snapshot.activeSpaces,
            displays: snapshot.displays
        )
        library.layouts.insert(layout, at: 0)
        library.selectedLayoutID = layout.id
        try persist()
        return layout
    }

    @discardableResult
    public func update(
        id: UUID,
        from snapshot: SavedWorkspaceLayout
    ) throws -> SavedWorkspaceLayout {
        let index = try index(of: id)
        // Keep "don't open" choices for apps that are captured again.
        let notLaunched = Set(
            library.layouts[index].applications.filter { !$0.launchIfNeeded }.map(\.bundleIdentifier)
        )
        library.layouts[index].applications = snapshot.applications.map { saved in
            var saved = saved
            if notLaunched.contains(saved.bundleIdentifier) {
                saved.launchIfNeeded = false
            }
            return saved
        }
        library.layouts[index].activeSpaces = snapshot.activeSpaces
        library.layouts[index].displays = snapshot.displays
        library.layouts[index].updatedAt = Date()
        library.selectedLayoutID = id
        // Replacing a whole layout is the edit people regret most; always
        // keep the version just before it, whatever the backup throttle says.
        try persist(forceBackup: true)
        return library.layouts[index]
    }

    public func rename(id: UUID, to name: String) throws {
        let index = try index(of: id)
        let validated = try Self.validatedName(name)
        if let other = layout(named: validated), other.id != id {
            throw StoreError.duplicateName
        }
        library.layouts[index].name = validated
        library.layouts[index].updatedAt = Date()
        try persist()
    }

    @discardableResult
    public func duplicate(id: UUID, copySuffix: String = "copy") throws -> SavedWorkspaceLayout {
        let index = try index(of: id)
        let source = library.layouts[index]
        let copy = SavedWorkspaceLayout(
            name: uniqueName(startingWith: "\(source.name) \(copySuffix)"),
            applications: source.applications,
            activeSpaces: source.activeSpaces,
            displays: source.displays
        )
        library.layouts.insert(copy, at: index + 1)
        library.selectedLayoutID = copy.id
        try persist()
        return copy
    }

    public func delete(id: UUID) throws {
        let index = try index(of: id)
        library.layouts.remove(at: index)
        if library.selectedLayoutID == id {
            let next = min(index, library.layouts.count - 1)
            library.selectedLayoutID = next >= 0 ? library.layouts[next].id : nil
        }
        try persist()
    }

    public func select(id: UUID) throws {
        _ = try index(of: id)
        library.selectedLayoutID = id
        try persist()
    }

    public func move(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var layouts = library.layouts
        let moving = source.sorted().map { layouts[$0] }
        for offset in source.sorted(by: >) {
            layouts.remove(at: offset)
        }
        let insertion = destination - source.filter { $0 < destination }.count
        layouts.insert(contentsOf: moving, at: max(0, min(insertion, layouts.count)))
        library.layouts = layouts
        try persist()
    }

    /// Assigns or clears a shortcut. Throws `shortcutInUse` when another
    /// layout already owns the same combination.
    public func setShortcut(_ shortcut: KeyCombo?, for id: UUID) throws {
        let index = try index(of: id)
        if let shortcut,
           let owner = library.layouts.first(where: { $0.id != id && $0.shortcut == shortcut }) {
            throw StoreError.shortcutInUse(layoutName: owner.name)
        }
        library.layouts[index].shortcut = shortcut
        try persist()
    }

    /// Removes every window of an app from a layout. Refuses to remove the
    /// last app, since a layout without apps has nothing to apply.
    public func removeApplication(bundleIdentifier: String, from id: UUID) throws {
        let index = try index(of: id)
        let applications = library.layouts[index].applications
        guard applications.contains(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            throw StoreError.applicationNotFound
        }
        let remaining = applications.filter { $0.bundleIdentifier != bundleIdentifier }
        guard !remaining.isEmpty else {
            throw StoreError.lastApplication
        }
        library.layouts[index].applications = remaining
        library.layouts[index].updatedAt = Date()
        try persist()
    }

    /// Chooses whether applying the layout opens the app when it isn't
    /// running, or only arranges it when it already is.
    public func setLaunchIfNeeded(
        _ launchIfNeeded: Bool,
        bundleIdentifier: String,
        in id: UUID
    ) throws {
        let index = try index(of: id)
        guard library.layouts[index].applications.contains(where: {
            $0.bundleIdentifier == bundleIdentifier
        }) else {
            throw StoreError.applicationNotFound
        }
        for appIndex in library.layouts[index].applications.indices
        where library.layouts[index].applications[appIndex].bundleIdentifier == bundleIdentifier {
            library.layouts[index].applications[appIndex].launchIfNeeded = launchIfNeeded
        }
        library.layouts[index].updatedAt = Date()
        try persist()
    }

    // MARK: - Import / export

    public func exportData(ids: [UUID]? = nil) throws -> Data {
        let selected = ids.map { wanted in
            library.layouts.filter { wanted.contains($0.id) }
        } ?? library.layouts
        return try LayoutTransfer.encode(selected)
    }

    /// Adds layouts from an export file. Imported layouts always get fresh
    /// identifiers, clashing names get a numeric suffix and clashing
    /// shortcuts are dropped so existing bindings keep working.
    @discardableResult
    public func importData(_ data: Data) throws -> ImportResult {
        let incoming = try LayoutTransfer.decode(data)
        var result = ImportResult()

        for layout in incoming {
            var shortcut = layout.shortcut.flatMap { $0.isValidGlobalShortcut ? $0 : nil }
            if let candidate = shortcut,
               library.layouts.contains(where: { $0.shortcut == candidate }) {
                shortcut = nil
                result.droppedShortcuts += 1
            }

            let imported = SavedWorkspaceLayout(
                name: uniqueName(startingWith: layout.name),
                updatedAt: layout.updatedAt,
                applications: layout.applications,
                activeSpaces: layout.activeSpaces,
                shortcut: shortcut,
                displays: layout.displays
            )
            library.layouts.append(imported)
            result.importedIDs.append(imported.id)
        }

        if library.selectedLayoutID == nil {
            library.selectedLayoutID = library.layouts.first?.id
        }
        try persist()
        return result
    }

    public struct ImportResult: Equatable, Sendable {
        public var importedIDs: [UUID] = []
        public var droppedShortcuts = 0
    }

    // MARK: - Helpers

    public func uniqueName(startingWith base: String) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = trimmed.isEmpty ? "Layout" : trimmed
        guard layout(named: root) != nil else {
            return root
        }
        var counter = 2
        while layout(named: "\(root) \(counter)") != nil {
            counter += 1
        }
        return "\(root) \(counter)"
    }

    private func index(of id: UUID) throws -> Int {
        guard let index = library.layouts.firstIndex(where: { $0.id == id }) else {
            throw StoreError.layoutNotFound
        }
        return index
    }

    private func normalizeSelection() {
        if let selected = library.selectedLayoutID,
           !library.layouts.contains(where: { $0.id == selected }) {
            library.selectedLayoutID = library.layouts.first?.id
        }
    }

    private static func validatedName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.emptyName
        }
        return String(trimmed.prefix(80))
    }

    /// Writes the library unless the file already holds exactly this
    /// content. The previous file is backed up first when a backup is due.
    private func persist(forceBackup: Bool = false) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let data = try Self.encode(library)
        let previous = try? Data(contentsOf: fileURL)
        if previous == data {
            return
        }
        // Selecting another layout (every apply does) isn't worth a backup;
        // otherwise docking a few times would push real edits out of history.
        if let previous,
           (try? Self.decoder().decode(SavedLayoutLibrary.self, from: previous))?.layouts != library.layouts {
            backUp(previous, force: forceBackup)
        }
        try data.write(to: fileURL, options: .atomic)
    }

    private static func encode(_ library: SavedLayoutLibrary) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(library)
    }

    // MARK: - Backups

    /// How many backups to keep and how often to take them.
    public struct BackupPolicy: Equatable, Sendable {
        /// Newest backups kept; older ones are deleted.
        public var maximumCount: Int
        /// At most one automatic backup per interval, so a burst of renames
        /// or reorders doesn't push older history out.
        public var minimumInterval: TimeInterval

        public init(maximumCount: Int, minimumInterval: TimeInterval) {
            self.maximumCount = maximumCount
            self.minimumInterval = minimumInterval
        }

        public static let standard = BackupPolicy(maximumCount: 10, minimumInterval: 10 * 60)
    }

    public struct Backup: Equatable, Identifiable, Sendable {
        public let url: URL
        public let date: Date
        public let layoutCount: Int

        public var id: URL { url }
    }

    /// Readable backups, newest first. Files that can't be read are left out.
    public func availableBackups() -> [Backup] {
        backupFiles().compactMap { file in
            guard let data = try? Data(contentsOf: file.url),
                  let library = try? Self.decoder().decode(SavedLayoutLibrary.self, from: data)
            else {
                return nil
            }
            return Backup(url: file.url, date: file.date, layoutCount: library.layouts.count)
        }
    }

    /// Replaces the library with a backup. The current file is backed up
    /// first, so a restore can itself be undone. A backup that can't be read
    /// throws and leaves everything as it was.
    public func restoreBackup(_ backup: Backup) throws {
        let restored: SavedLayoutLibrary
        do {
            let data = try Data(contentsOf: backup.url)
            restored = try Self.decoder().decode(SavedLayoutLibrary.self, from: data)
        } catch {
            throw StoreError.backupUnreadable
        }

        let data = try Self.encode(restored)
        if let current = try? Data(contentsOf: fileURL), current != data {
            backUp(current, force: true)
        }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
        library = restored
        normalizeSelection()
    }

    /// Copies `data` (the file as it was before a write) into the backups
    /// folder and prunes old copies. Failures are logged, never thrown: a
    /// missing backup must not stop the user's change from being saved.
    private func backUp(_ data: Data, force: Bool) {
        let date = now()
        if !force, let newest = backupFiles().first?.date {
            let elapsed = date.timeIntervalSince(newest)
            // A clock that jumped backwards shouldn't block backups for good.
            if elapsed >= 0, elapsed < backupPolicy.minimumInterval {
                return
            }
        }

        do {
            try FileManager.default.createDirectory(
                at: backupsDirectoryURL,
                withIntermediateDirectories: true
            )
            var stamp = date
            var url = backupURL(for: stamp)
            while FileManager.default.fileExists(atPath: url.path) {
                stamp = stamp.addingTimeInterval(0.001)
                url = backupURL(for: stamp)
            }
            try data.write(to: url, options: .atomic)
        } catch {
            logger.error("Couldn't write a backup: \(error.localizedDescription, privacy: .public)")
            return
        }

        for stale in backupFiles().dropFirst(max(backupPolicy.maximumCount, 1)) {
            do {
                try FileManager.default.removeItem(at: stale.url)
            } catch {
                logger.error("Couldn't remove an old backup: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func backupURL(for date: Date) -> URL {
        backupsDirectoryURL.appendingPathComponent(
            "\(Self.backupPrefix)\(Self.backupDateFormatter.string(from: date)).json"
        )
    }

    /// Backup files with the date from their name, newest first.
    private func backupFiles() -> [(url: URL, date: Date)] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: backupsDirectoryURL,
            includingPropertiesForKeys: nil
        )) ?? []
        return urls.compactMap { url -> (url: URL, date: Date)? in
            guard url.lastPathComponent.hasPrefix(Self.backupPrefix),
                  url.pathExtension == "json"
            else {
                return nil
            }
            let stamp = url.deletingPathExtension().lastPathComponent
                .dropFirst(Self.backupPrefix.count)
            guard let date = Self.backupDateFormatter.date(from: String(stamp)) else {
                return nil
            }
            return (url, date)
        }
        .sorted { $0.date > $1.date }
    }

    public static let backupsFolderName = "Backups"
    private static let backupPrefix = "layouts-"

    /// ISO 8601 basic format (no colons, which Finder shows as slashes), in
    /// UTC with milliseconds, e.g. `20261125T103000.123Z`.
    private static let backupDateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [
            .withYear, .withMonth, .withDay, .withTime, .withFractionalSeconds, .withTimeZone
        ]
        return formatter
    }()

    private static func decoder() -> JSONDecoder {
        JSONDecoder()
    }

    public static let applicationSupportFolderName = "Deskset"

    public static func defaultFileURL() -> URL {
        applicationSupportDirectory()
            .appendingPathComponent(applicationSupportFolderName, isDirectory: true)
            .appendingPathComponent("layouts.json")
    }

    /// Locations used by earlier, pre-release builds of the app.
    static func legacyFileURLs() -> [URL] {
        ["Çalışma Düzeni"].map {
            applicationSupportDirectory()
                .appendingPathComponent($0, isDirectory: true)
                .appendingPathComponent("layouts.json")
        }
    }

    private static func applicationSupportDirectory() -> URL {
        FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.homeDirectoryForCurrentUser
    }

    public enum StoreError: Error, Equatable {
        case layoutNotFound
        case emptyName
        case duplicateName
        case shortcutInUse(layoutName: String)
        case applicationNotFound
        /// Removing the app would leave the layout empty.
        case lastApplication
        case backupUnreadable
    }
}
