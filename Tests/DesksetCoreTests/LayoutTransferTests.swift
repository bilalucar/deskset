import Foundation
import XCTest
@testable import DesksetCore

final class LayoutTransferTests: XCTestCase {
    func testExportImportRoundTripAssignsNewIdentity() throws {
        let source = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let original = try source.create(name: "Focus", from: Fixtures.snapshot())
        try source.setShortcut(Fixtures.cmdOptW, for: original.id)
        let data = try source.exportData()

        let target = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let result = try target.importData(data)

        XCTAssertEqual(result.importedIDs.count, 1)
        let imported = try XCTUnwrap(target.layouts.first)
        XCTAssertNotEqual(imported.id, original.id)
        XCTAssertEqual(imported.name, "Focus")
        XCTAssertEqual(imported.shortcut, Fixtures.cmdOptW)
        XCTAssertEqual(imported.applications, original.applications)
        XCTAssertEqual(target.selectedLayout?.id, imported.id)
    }

    func testImportRenamesClashesAndDropsTakenShortcuts() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let existing = try store.create(name: "Focus", from: Fixtures.snapshot())
        try store.setShortcut(Fixtures.cmdOptW, for: existing.id)

        let data = try store.exportData()
        let result = try store.importData(data)

        XCTAssertEqual(result.droppedShortcuts, 1)
        XCTAssertEqual(store.layouts.map(\.name), ["Focus", "Focus 2"])
        XCTAssertNil(store.layouts[1].shortcut)
        XCTAssertEqual(store.layouts[0].shortcut, Fixtures.cmdOptW)
    }

    func testImportDropsInvalidShortcuts() throws {
        let json = """
        {"format":"io.github.deskset.layouts","version":1,"exportedAt":"2026-01-01T00:00:00Z",
         "layouts":[{"name":"Typed","applications":[],"activeSpaces":[],"shortcut":{"keyCode":0,"modifiers":0}}]}
        """
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        try store.importData(Data(json.utf8))
        XCTAssertNil(store.layouts.first?.shortcut, "Plain 'A' must never become a global hotkey")
    }

    func testImportsOldFilesWithoutLaunchOptionAsLaunching() throws {
        let json = """
        {"format":"io.github.deskset.layouts","version":1,"exportedAt":"2026-01-01T00:00:00Z",
         "layouts":[{"name":"Old","activeSpaces":[],"applications":[
           {"bundleIdentifier":"com.example.editor","applicationName":"Editor","screenIndex":0,
            "displayIdentifier":"Main","spaceIndex":0,"frame":{"x":0,"y":0,"width":1,"height":1}}
         ]}]}
        """
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        try store.importData(Data(json.utf8))
        XCTAssertEqual(store.layouts.first?.applications.map(\.launchIfNeeded), [true])
    }

    func testLaunchOptionSurvivesExportAndImport() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        try store.create(
            name: "Mixed",
            from: Fixtures.snapshot([Fixtures.app("Editor"), Fixtures.app("Preview", launchIfNeeded: false)])
        )
        let other = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        try other.importData(try store.exportData())
        let flags = other.layouts.first.map { layout in
            Dictionary(uniqueKeysWithValues: layout.applications.map { ($0.applicationName, $0.launchIfNeeded) })
        }
        XCTAssertEqual(flags, ["Editor": true, "Preview": false])
    }

    func testExportSubset() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL())
        let a = try store.create(name: "A", from: Fixtures.snapshot())
        try store.create(name: "B", from: Fixtures.snapshot())
        let layouts = try LayoutTransfer.decode(try store.exportData(ids: [a.id]))
        XCTAssertEqual(layouts.map(\.name), ["A"])
    }

    func testAcceptsRawLibraryFile() throws {
        let url = Fixtures.temporaryStoreURL()
        let store = SavedLayoutStore(fileURL: url)
        try store.create(name: "Backup", from: Fixtures.snapshot())
        let layouts = try LayoutTransfer.decode(try Data(contentsOf: url))
        XCTAssertEqual(layouts.map(\.name), ["Backup"])
    }

    func testRejectsForeignAndFutureFiles() {
        XCTAssertThrowsError(try LayoutTransfer.decode(Data("{\"hello\":1}".utf8))) {
            XCTAssertEqual($0 as? LayoutTransfer.TransferError, .unrecognizedFile)
        }
        let future = """
        {"format":"io.github.deskset.layouts","version":99,"exportedAt":"2026-01-01T00:00:00Z","layouts":[]}
        """
        XCTAssertThrowsError(try LayoutTransfer.decode(Data(future.utf8))) {
            XCTAssertEqual($0 as? LayoutTransfer.TransferError, .unsupportedVersion(99))
        }
    }
}
