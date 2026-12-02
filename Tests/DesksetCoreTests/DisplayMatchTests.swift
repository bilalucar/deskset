import XCTest
@testable import DesksetCore

final class DisplayMatchTests: XCTestCase {
    private let laptop = ConnectedDisplay(identifier: "LAPTOP", isBuiltIn: true, isMain: true)
    private let left = ConnectedDisplay(identifier: "LEFT", isBuiltIn: false, isMain: false)
    private let right = ConnectedDisplay(identifier: "RIGHT", isBuiltIn: false, isMain: false)

    private func layout(
        _ name: String,
        displays: [ConnectedDisplay],
        apps: [SavedApplicationLayout] = [Fixtures.app("Editor")]
    ) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(
            name: name,
            applications: apps,
            activeSpaces: [],
            displays: displays.map { SavedDisplay(identifier: $0.identifier, isBuiltIn: $0.isBuiltIn) }
        )
    }

    func testThreeDisplayLayoutIsRefusedOnLaptopAlone() {
        let triple = layout("Triple", displays: [left, laptop, right])
        XCTAssertEqual(triple.displayMatch(for: [laptop]), .mismatch(required: 3, connected: 1))
        XCTAssertFalse(triple.displayMatch(for: [laptop]).isApplicable)
    }

    func testFewerDisplaysThanConnectedIsAlsoRefused() {
        let single = layout("Laptop", displays: [laptop])
        XCTAssertEqual(single.displayMatch(for: [left, laptop]), .mismatch(required: 1, connected: 2))
    }

    func testSameMonitorsMatchExactlyInAnyOrder() {
        let double = layout("Double", displays: [laptop, left])
        XCTAssertEqual(double.displayMatch(for: [left, laptop]), .exact)
    }

    func testOtherMonitorsWithSameArrangementStillFit() {
        // Same desk shape, but a monitor got a new UUID (other port, other desk).
        let double = layout("Double", displays: [laptop, left])
        let otherMonitor = ConnectedDisplay(identifier: "NEW", isBuiltIn: false, isMain: false)
        XCTAssertEqual(double.displayMatch(for: [laptop, otherMonitor]), .sameArrangement)
        XCTAssertEqual(double.displayMatch(for: [left, right]), .sameCount)
    }

    func testLegacyLayoutNeedsTheDisplaysItsWindowsUsed() {
        let legacy = SavedWorkspaceLayout(
            name: "Old",
            applications: [Fixtures.app("A", screen: 0), Fixtures.app("B", screen: 1)],
            activeSpaces: []
        )
        XCTAssertEqual(legacy.requiredDisplayCount, 2)
        XCTAssertEqual(legacy.displayMatch(for: [laptop]), .mismatch(required: 2, connected: 1))
        XCTAssertEqual(legacy.displayMatch(for: [laptop, left]), .enoughDisplays)
        XCTAssertEqual(legacy.displayMatch(for: [left, laptop, right]), .enoughDisplays)
    }

    func testBestMatchPrefersTheSameMonitors() {
        let home = layout("Home", displays: [laptop, ConnectedDisplay(identifier: "HOME", isBuiltIn: false, isMain: false)])
        let office = layout("Office", displays: [laptop, left])
        let solo = layout("Solo", displays: [laptop])

        XCTAssertEqual(SavedWorkspaceLayout.bestMatch(in: [home, office, solo], for: [laptop, left])?.name, "Office")
        XCTAssertEqual(SavedWorkspaceLayout.bestMatch(in: [home, office, solo], for: [laptop])?.name, "Solo")
    }

    func testBestMatchTieGoesToFirstListed() {
        let first = layout("First", displays: [laptop, left])
        let second = layout("Second", displays: [laptop, left])
        XCTAssertEqual(SavedWorkspaceLayout.bestMatch(in: [first, second], for: [laptop, left])?.name, "First")
    }

    func testNoMatchWhenNothingFits() {
        let triple = layout("Triple", displays: [left, laptop, right])
        XCTAssertNil(SavedWorkspaceLayout.bestMatch(in: [triple], for: [laptop]))
    }

    func testDisplaysSurviveEncodingAndOldFilesDecode() throws {
        let original = layout("Double", displays: [laptop, left])
        let decoded = try JSONDecoder().decode(
            SavedWorkspaceLayout.self,
            from: JSONEncoder().encode(original)
        )
        XCTAssertEqual(decoded.displays, original.displays)

        let old = #"{"name":"Old","applications":[],"activeSpaces":[]}"#
        let legacy = try JSONDecoder().decode(SavedWorkspaceLayout.self, from: Data(old.utf8))
        XCTAssertEqual(legacy.displays, [])
    }

    func testStoreKeepsDisplaysOnCreateUpdateAndDuplicate() throws {
        let store = SavedLayoutStore(fileURL: Fixtures.temporaryStoreURL(), legacyFileURLs: [])
        let created = try store.create(name: "Desk", from: layout("x", displays: [laptop, left]))
        XCTAssertEqual(created.displays.count, 2)

        let updated = try store.update(id: created.id, from: layout("x", displays: [laptop]))
        XCTAssertEqual(updated.displays.count, 1)

        let copy = try store.duplicate(id: created.id)
        XCTAssertEqual(copy.displays, updated.displays)

        let reloaded = SavedLayoutStore(fileURL: store.fileURL, legacyFileURLs: [])
        XCTAssertEqual(reloaded.layout(id: created.id)?.displays, updated.displays)
    }
}
