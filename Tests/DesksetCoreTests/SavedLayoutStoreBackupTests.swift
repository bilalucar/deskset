import Foundation
import XCTest
@testable import DesksetCore

final class SavedLayoutStoreBackupTests: XCTestCase {
    /// A clock tests move by hand.
    private final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        func advance(minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
    }

    private var clock = Clock()

    override func setUp() {
        super.setUp()
        clock = Clock()
    }

    private func makeStore(
        url: URL = Fixtures.temporaryStoreURL(),
        policy: SavedLayoutStore.BackupPolicy = .standard
    ) -> SavedLayoutStore {
        let clock = clock
        return SavedLayoutStore(fileURL: url, backupPolicy: policy, now: { clock.now })
    }

    private func backupFileNames(_ store: SavedLayoutStore) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: store.backupsDirectoryURL.path)) ?? [])
            .sorted()
    }

    func testFirstWriteHasNothingToBackUp() throws {
        let store = makeStore()
        try store.create(name: "A", from: Fixtures.snapshot())
        XCTAssertTrue(store.availableBackups().isEmpty)
    }

    func testChangeBacksUpPreviousFile() throws {
        let store = makeStore()
        try store.create(name: "A", from: Fixtures.snapshot())
        let before = try Data(contentsOf: store.fileURL)

        clock.advance(minutes: 1)
        try store.create(name: "B", from: Fixtures.snapshot())

        let backups = store.availableBackups()
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(backups.first?.layoutCount, 1)
        XCTAssertEqual(backups.first?.date, clock.now)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(backups.first).url), before)
        let name = try XCTUnwrap(backups.first?.url.lastPathComponent)
        XCTAssertEqual(name, "layouts-20270115T080100.000Z.json")
    }

    func testReplacingWithOpenWindowsAlwaysKeepsThePreviousVersion() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        clock.advance(minutes: 1)
        try store.rename(id: layout.id, to: "B") // first backup; starts the throttle

        clock.advance(minutes: 1)
        let beforeFirstReplace = try Data(contentsOf: store.fileURL)
        try store.update(id: layout.id, from: Fixtures.snapshot([Fixtures.app("Mail")]))
        clock.advance(minutes: 1)
        let beforeSecondReplace = try Data(contentsOf: store.fileURL)
        try store.update(id: layout.id, from: Fixtures.snapshot([Fixtures.app("Notes")]))

        // Both replacements fall inside the 10-minute throttle, yet each one
        // left the version it overwrote in the backups.
        let backups = store.availableBackups()
        XCTAssertEqual(backups.count, 3)
        XCTAssertEqual(try Data(contentsOf: backups[0].url), beforeSecondReplace)
        XCTAssertEqual(try Data(contentsOf: backups[1].url), beforeFirstReplace)
    }

    func testRenameInsideThrottleWindowIsNotForced() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        clock.advance(minutes: 1)
        try store.rename(id: layout.id, to: "B")
        clock.advance(minutes: 1)
        try store.rename(id: layout.id, to: "C")
        XCTAssertEqual(store.availableBackups().count, 1)
    }

    func testSelectionChangeAloneIsNotBackedUp() throws {
        let store = makeStore()
        let first = try store.create(name: "A", from: Fixtures.snapshot())
        clock.advance(minutes: 1)
        let second = try store.create(name: "B", from: Fixtures.snapshot())
        let backupsAfterEdit = store.availableBackups().count

        // Applying layouts (each apply selects it) over hours must not
        // replace real backups with copies that differ only in selection.
        for hour in 1...12 {
            clock.advance(minutes: 60)
            try store.select(id: hour.isMultiple(of: 2) ? first.id : second.id)
        }

        XCTAssertEqual(store.availableBackups().count, backupsAfterEdit)
        XCTAssertEqual(store.selectedLayout?.id, first.id, "the selection is still saved")
        let reloaded = makeStore(url: store.fileURL)
        XCTAssertEqual(reloaded.selectedLayout?.id, first.id)
    }

    func testNoOpWriteDoesNotBackUpOrRewrite() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        let modified = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.modificationDate]

        clock.advance(minutes: 60)
        try store.select(id: layout.id) // already selected: same content
        try store.setShortcut(nil, for: layout.id) // already empty

        XCTAssertTrue(store.availableBackups().isEmpty)
        XCTAssertEqual(
            try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.modificationDate] as? Date,
            modified as? Date
        )
    }

    func testThrottleSkipsBackupsInsideWindow() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B") // first backup
        XCTAssertEqual(store.availableBackups().count, 1)

        clock.advance(minutes: 5)
        try store.rename(id: layout.id, to: "C")
        clock.advance(minutes: 4.9)
        try store.rename(id: layout.id, to: "D")
        XCTAssertEqual(store.availableBackups().count, 1, "edits inside the window add no backups")
        XCTAssertEqual(store.layouts.first?.name, "D", "the edits themselves are saved")
    }

    func testThrottleAllowsBackupOutsideWindow() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        clock.advance(minutes: 10)
        try store.rename(id: layout.id, to: "C")
        XCTAssertEqual(store.availableBackups().count, 2)
    }

    func testThrottleIgnoresClockGoingBackwards() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        clock.advance(minutes: -60)
        try store.rename(id: layout.id, to: "C")
        XCTAssertEqual(store.availableBackups().count, 2)
    }

    func testThrottleSurvivesRelaunch() throws {
        let url = Fixtures.temporaryStoreURL()
        let first = makeStore(url: url)
        let layout = try first.create(name: "A", from: Fixtures.snapshot())
        try first.rename(id: layout.id, to: "B")

        clock.advance(minutes: 2)
        let second = makeStore(url: url)
        try second.rename(id: layout.id, to: "C")
        XCTAssertEqual(second.availableBackups().count, 1)
    }

    func testPruningKeepsNewestTenOrderedNewestFirst() throws {
        let store = makeStore()
        let layout = try store.create(name: "Name 0", from: Fixtures.snapshot())
        for index in 1...14 {
            clock.advance(minutes: 11)
            try store.rename(id: layout.id, to: "Name \(index)")
        }

        let backups = store.availableBackups()
        XCTAssertEqual(backups.count, 10)
        XCTAssertEqual(backupFileNames(store).count, 10)
        XCTAssertEqual(backups.map(\.date), backups.map(\.date).sorted(by: >))
        XCTAssertEqual(backups.first?.date, clock.now)

        // The newest backup holds the name just before the last rename.
        let newest = SavedLayoutStore(fileURL: try XCTUnwrap(backups.first).url)
        XCTAssertEqual(newest.layouts.first?.name, "Name 13")
        let oldest = SavedLayoutStore(fileURL: try XCTUnwrap(backups.last).url)
        XCTAssertEqual(oldest.layouts.first?.name, "Name 4")
    }

    func testCustomPolicyCount() throws {
        let store = makeStore(policy: .init(maximumCount: 3, minimumInterval: 0))
        let layout = try store.create(name: "Name 0", from: Fixtures.snapshot())
        for index in 1...6 {
            clock.advance(minutes: 0.01)
            try store.rename(id: layout.id, to: "Name \(index)")
        }
        XCTAssertEqual(store.availableBackups().count, 3)
    }

    func testIgnoresUnrelatedFilesInBackupsFolder() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        try Data("x".utf8).write(to: store.backupsDirectoryURL.appendingPathComponent("notes.txt"))
        try Data("x".utf8).write(to: store.backupsDirectoryURL.appendingPathComponent("layouts-garbage.json"))
        XCTAssertEqual(store.availableBackups().count, 1)
    }

    func testRestoreRoundTripBacksUpCurrentFileFirst() throws {
        let url = Fixtures.temporaryStoreURL()
        let store = makeStore(url: url)
        let a = try store.create(name: "A", from: Fixtures.snapshot())
        try store.setShortcut(Fixtures.cmdOptW, for: a.id) // backup 1: A without shortcut
        clock.advance(minutes: 11)
        try store.delete(id: a.id) // backup 2: A with shortcut
        try store.create(name: "B", from: Fixtures.snapshot())
        try store.create(name: "C", from: Fixtures.snapshot())
        XCTAssertEqual(store.layouts.map(\.name), ["C", "B"])
        XCTAssertEqual(store.availableBackups().count, 2)

        let backup = try XCTUnwrap(store.availableBackups().first)
        XCTAssertEqual(backup.layoutCount, 1)

        // Inside the throttle window: the restore still makes its own backup.
        clock.advance(minutes: 1)
        try store.restoreBackup(backup)
        XCTAssertEqual(store.layouts.map(\.name), ["A"])
        XCTAssertEqual(store.layouts.first?.shortcut, Fixtures.cmdOptW)
        XCTAssertEqual(store.selectedLayout?.id, a.id)

        let backups = store.availableBackups()
        XCTAssertEqual(backups.count, 3)
        XCTAssertEqual(backups.first?.layoutCount, 2, "the pre-restore library was saved")
        XCTAssertEqual(backups.first?.date, clock.now)

        // Persisted, and the restore can be undone from its own backup.
        XCTAssertEqual(makeStore(url: url).layouts.map(\.name), ["A"])
        try store.restoreBackup(try XCTUnwrap(backups.first))
        XCTAssertEqual(store.layouts.map(\.name), ["C", "B"])
    }

    func testRestoreWithinSameMillisecondKeepsBothBackups() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        let backup = try XCTUnwrap(store.availableBackups().first)
        try store.restoreBackup(backup) // same clock value as the first backup
        XCTAssertEqual(store.availableBackups().count, 2)
        XCTAssertEqual(store.layouts.first?.name, "A")
    }

    func testRestoringCorruptBackupFailsWithoutTouchingCurrentFile() throws {
        let store = makeStore()
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        let backup = try XCTUnwrap(store.availableBackups().first)
        try Data("not json".utf8).write(to: backup.url)
        XCTAssertTrue(store.availableBackups().isEmpty, "unreadable backups aren't offered")

        let before = try Data(contentsOf: store.fileURL)
        clock.advance(minutes: 60)
        XCTAssertThrowsError(try store.restoreBackup(backup)) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .backupUnreadable)
        }
        XCTAssertEqual(try Data(contentsOf: store.fileURL), before)
        XCTAssertEqual(store.layouts.map(\.name), ["B"])
        XCTAssertEqual(backupFileNames(store).count, 1, "no extra backup was made")
    }

    func testRestoringMissingBackupFails() throws {
        let store = makeStore()
        try store.create(name: "A", from: Fixtures.snapshot())
        let missing = SavedLayoutStore.Backup(
            url: store.backupsDirectoryURL.appendingPathComponent("layouts-20270115T080000.000Z.json"),
            date: clock.now,
            layoutCount: 1
        )
        XCTAssertThrowsError(try store.restoreBackup(missing))
        XCTAssertEqual(store.layouts.map(\.name), ["A"])
    }

    func testUnwritableBackupsFolderDoesNotBreakSaving() throws {
        let url = Fixtures.temporaryStoreURL()
        let store = makeStore(url: url)
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        // A plain file where the folder should be makes creating it fail.
        try Data().write(to: URL(fileURLWithPath: store.backupsDirectoryURL.path, isDirectory: false))

        clock.advance(minutes: 60)
        XCTAssertNoThrow(try store.rename(id: layout.id, to: "B"))
        XCTAssertEqual(makeStore(url: url).layouts.map(\.name), ["B"])
        XCTAssertTrue(store.availableBackups().isEmpty)
    }

    func testReadOnlyBackupsFolderDoesNotBreakSaving() throws {
        let url = Fixtures.temporaryStoreURL()
        let store = makeStore(url: url)
        let layout = try store.create(name: "A", from: Fixtures.snapshot())
        try store.rename(id: layout.id, to: "B")
        let folder = store.backupsDirectoryURL.path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

        clock.advance(minutes: 60)
        XCTAssertNoThrow(try store.rename(id: layout.id, to: "C"))
        XCTAssertEqual(makeStore(url: url).layouts.map(\.name), ["C"])
    }
}
