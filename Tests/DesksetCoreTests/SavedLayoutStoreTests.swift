import Foundation
import XCTest
@testable import DesksetCore

final class SavedLayoutStoreTests: XCTestCase {
    func testNewStoreStartsEmpty() {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        XCTAssertTrue(store.layouts.isEmpty)
        XCTAssertNil(store.selectedLayout)
    }

    func testCreateUpdateKeepsNameAndSelects() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let created = try store.create(name: "  Focus  ", from: Fixtures.snapshot([]))
        XCTAssertEqual(created.name, "Focus")
        XCTAssertEqual(store.selectedLayout?.id, created.id)

        let updated = try store.update(
            id: created.id,
            from: Fixtures.snapshot([Fixtures.app("A"), Fixtures.app("B")])
        )
        XCTAssertEqual(updated.name, "Focus")
        XCTAssertEqual(updated.applications.count, 2)
    }

    func testUpdateKeepsShortcut() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let created = try store.create(name: "Focus", from: Fixtures.snapshot())
        try store.setShortcut(Fixtures.cmdOptW, for: created.id)
        let updated = try store.update(id: created.id, from: Fixtures.snapshot())
        XCTAssertEqual(updated.shortcut, Fixtures.cmdOptW)
    }

    func testRejectsEmptyNames() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        XCTAssertThrowsError(try store.create(name: "   ", from: Fixtures.snapshot())) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .emptyName)
        }
        let created = try store.create(name: "Ok", from: Fixtures.snapshot())
        XCTAssertThrowsError(try store.rename(id: created.id, to: ""))
    }

    func testNamesStayUnique() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let first = try store.create(name: "Focus", from: Fixtures.snapshot())
        let second = try store.create(name: "focus", from: Fixtures.snapshot())
        XCTAssertEqual(second.name, "focus 2")
        XCTAssertThrowsError(try store.rename(id: second.id, to: "FOCUS")) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .duplicateName)
        }
        try store.rename(id: first.id, to: "FOCUS") // renaming itself is fine
    }

    func testPersistsAcrossInstances() throws {
        let url = Fixtures.temporaryStoreURL()
        let first = SavedLayoutStore(fileURL: url)
        let created = try first.create(name: "Persisted", from: Fixtures.snapshot())
        try first.setShortcut(Fixtures.cmdOptW, for: created.id)

        let second = SavedLayoutStore(fileURL: url)
        XCTAssertEqual(second.layouts.map(\.name), ["Persisted"])
        XCTAssertEqual(second.layouts.first?.shortcut, Fixtures.cmdOptW)
        XCTAssertEqual(second.selectedLayout?.id, created.id)
    }

    func testShortcutsMustBeUnique() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let first = try store.create(name: "One", from: Fixtures.snapshot())
        let second = try store.create(name: "Two", from: Fixtures.snapshot())

        try store.setShortcut(Fixtures.cmdOptW, for: first.id)
        XCTAssertThrowsError(try store.setShortcut(Fixtures.cmdOptW, for: second.id)) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .shortcutInUse(layoutName: "One"))
        }
        // Re-assigning the same combo to its owner is fine, and clearing works.
        try store.setShortcut(Fixtures.cmdOptW, for: first.id)
        try store.setShortcut(nil, for: first.id)
        try store.setShortcut(Fixtures.cmdOptW, for: second.id)
    }

    func testDeleteSelectsNeighbour() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let a = try store.create(name: "A", from: Fixtures.snapshot())
        let b = try store.create(name: "B", from: Fixtures.snapshot())
        // Order is newest first: B, A.
        try store.delete(id: b.id)
        XCTAssertEqual(store.selectedLayout?.id, a.id)
        try store.delete(id: a.id)
        XCTAssertNil(store.selectedLayout)
    }

    func testDuplicateCreatesUniqueNameWithoutShortcut() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let original = try store.create(name: "Focus", from: Fixtures.snapshot())
        try store.setShortcut(Fixtures.cmdOptW, for: original.id)

        let copy = try store.duplicate(id: original.id)
        let second = try store.duplicate(id: original.id)
        XCTAssertEqual(copy.name, "Focus copy")
        XCTAssertEqual(second.name, "Focus copy 2")
        XCTAssertNil(copy.shortcut)
    }

    func testMoveReordersLayouts() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        try store.create(name: "C", from: Fixtures.snapshot())
        try store.create(name: "B", from: Fixtures.snapshot())
        try store.create(name: "A", from: Fixtures.snapshot())
        XCTAssertEqual(store.layouts.map(\.name), ["A", "B", "C"])

        try store.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(store.layouts.map(\.name), ["B", "C", "A"])
        try store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(store.layouts.map(\.name), ["A", "B", "C"])
    }

    func testMigratesLegacyFile() throws {
        let legacyURL = Fixtures.temporaryStoreURL()
        let legacy = SavedLayoutStore(fileURL: legacyURL)
        try legacy.create(name: "From old build", from: Fixtures.snapshot())

        let store = SavedLayoutStore(
            fileURL: Fixtures.temporaryStoreURL(),
            legacyFileURLs: [legacyURL]
        )
        XCTAssertEqual(store.layouts.map(\.name), ["From old build"])
        XCTAssertTrue(store.didMigrateLegacyFile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacyURL.path))
    }

    func testCorruptFileIsMovedAsideNotOverwritten() throws {
        let url = Fixtures.temporaryStoreURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: url)

        let store = SavedLayoutStore(fileURL: url)
        XCTAssertTrue(store.layouts.isEmpty)
        let backup = try XCTUnwrap(store.recoveredCorruptFileURL)
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), "not json")
    }

    // MARK: - Editing apps

    private static let longAgo = Date(timeIntervalSince1970: 1_000_000)

    /// A store with one layout last updated long ago, so edits visibly bump it.
    private func makeStoreWithApps(
        _ apps: [SavedApplicationLayout] = [Fixtures.app("Editor"), Fixtures.app("Finder")],
        url: URL = Fixtures.temporaryStoreURL()
    ) throws -> (SavedLayoutStore, UUID) {
        let store = SavedLayoutStore(fileURL: url)
        let old = SavedWorkspaceLayout(
            name: "Work",
            updatedAt: Self.longAgo,
            applications: apps,
            activeSpaces: []
        )
        let result = try store.importData(try LayoutTransfer.encode([old]))
        return (store, try XCTUnwrap(result.importedIDs.first))
    }

    private func names(_ store: SavedLayoutStore, _ id: UUID) -> [String]? {
        store.layout(id: id)?.applications.map(\.applicationName)
    }

    private func launchFlags(_ store: SavedLayoutStore, _ id: UUID) -> [Bool]? {
        store.layout(id: id)?.applications.map(\.launchIfNeeded)
    }

    func testRemoveApplication() throws {
        let (store, id) = try makeStoreWithApps()
        try store.removeApplication(bundleIdentifier: "com.example.finder", from: id)
        XCTAssertEqual(names(store, id), ["Editor"])
        XCTAssertGreaterThan(try XCTUnwrap(store.layout(id: id)?.updatedAt), Self.longAgo)
    }

    func testRemoveApplicationRemovesEveryWindowOfThatApp() throws {
        let (store, id) = try makeStoreWithApps([
            Fixtures.app("Editor"),
            Fixtures.app("Finder", space: 0),
            Fixtures.app("Finder", space: 1)
        ])
        try store.removeApplication(bundleIdentifier: "com.example.finder", from: id)
        XCTAssertEqual(names(store, id), ["Editor"])
    }

    func testRemoveUnknownApplicationThrows() throws {
        let (store, id) = try makeStoreWithApps()
        XCTAssertThrowsError(
            try store.removeApplication(bundleIdentifier: "com.example.missing", from: id)
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .applicationNotFound)
        }
        XCTAssertEqual(names(store, id), ["Editor", "Finder"])
        XCTAssertEqual(store.layout(id: id)?.updatedAt, Self.longAgo)
    }

    func testRemoveFromUnknownLayoutThrows() throws {
        let (store, _) = try makeStoreWithApps()
        XCTAssertThrowsError(
            try store.removeApplication(bundleIdentifier: "com.example.editor", from: UUID())
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .layoutNotFound)
        }
    }

    func testRemovingTheLastApplicationIsRefused() throws {
        let url = Fixtures.temporaryStoreURL()
        let (store, id) = try makeStoreWithApps([Fixtures.app("Editor")], url: url)
        XCTAssertThrowsError(
            try store.removeApplication(bundleIdentifier: "com.example.editor", from: id)
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .lastApplication)
        }
        XCTAssertEqual(names(store, id), ["Editor"])
        XCTAssertEqual(names(SavedLayoutStore(fileURL: url), id), ["Editor"])
    }

    func testRemovingTheOnlyAppWithSeveralWindowsIsRefused() throws {
        let (store, id) = try makeStoreWithApps([
            Fixtures.app("Editor", space: 0),
            Fixtures.app("Editor", space: 1)
        ])
        XCTAssertThrowsError(
            try store.removeApplication(bundleIdentifier: "com.example.editor", from: id)
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .lastApplication)
        }
        XCTAssertEqual(names(store, id), ["Editor", "Editor"])
    }

    func testRemovedApplicationStaysRemovedAfterReload() throws {
        let url = Fixtures.temporaryStoreURL()
        let (store, id) = try makeStoreWithApps(url: url)
        try store.removeApplication(bundleIdentifier: "com.example.finder", from: id)
        XCTAssertEqual(names(SavedLayoutStore(fileURL: url), id), ["Editor"])
    }

    func testSetLaunchIfNeeded() throws {
        let (store, id) = try makeStoreWithApps()
        try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.finder", in: id)
        XCTAssertEqual(launchFlags(store, id), [true, false])
        XCTAssertGreaterThan(try XCTUnwrap(store.layout(id: id)?.updatedAt), Self.longAgo)

        try store.setLaunchIfNeeded(true, bundleIdentifier: "com.example.finder", in: id)
        XCTAssertEqual(launchFlags(store, id), [true, true])
    }

    func testSetLaunchIfNeededAppliesToEveryWindowOfThatApp() throws {
        let (store, id) = try makeStoreWithApps([
            Fixtures.app("Editor"),
            Fixtures.app("Finder", space: 0),
            Fixtures.app("Finder", space: 1)
        ])
        try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.finder", in: id)
        XCTAssertEqual(launchFlags(store, id), [true, false, false])
    }

    func testSetLaunchIfNeededPersistsAfterReload() throws {
        let url = Fixtures.temporaryStoreURL()
        let (store, id) = try makeStoreWithApps(url: url)
        try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.finder", in: id)
        XCTAssertEqual(launchFlags(SavedLayoutStore(fileURL: url), id), [true, false])
    }

    func testSetLaunchIfNeededForUnknownAppOrLayoutThrows() throws {
        let (store, id) = try makeStoreWithApps()
        XCTAssertThrowsError(
            try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.missing", in: id)
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .applicationNotFound)
        }
        XCTAssertThrowsError(
            try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.editor", in: UUID())
        ) {
            XCTAssertEqual($0 as? SavedLayoutStore.StoreError, .layoutNotFound)
        }
        XCTAssertEqual(launchFlags(store, id), [true, true])
    }

    func testUpdateFromWindowsKeepsLaunchChoice() throws {
        let (store, id) = try makeStoreWithApps()
        try store.setLaunchIfNeeded(false, bundleIdentifier: "com.example.finder", in: id)
        let updated = try store.update(
            id: id,
            from: Fixtures.snapshot([Fixtures.app("Finder"), Fixtures.app("Mail")])
        )
        XCTAssertEqual(updated.applications.map(\.launchIfNeeded), [false, true])
    }
}
