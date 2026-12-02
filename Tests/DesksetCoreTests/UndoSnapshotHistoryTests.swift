import XCTest
@testable import DesksetCore

final class UndoSnapshotHistoryTests: XCTestCase {
    private let laptop = ConnectedDisplay(identifier: "LAPTOP", isBuiltIn: true, isMain: true)
    private let monitor = ConnectedDisplay(identifier: "MONITOR", isBuiltIn: false, isMain: false)
    private let otherMonitor = ConnectedDisplay(identifier: "OTHER", isBuiltIn: false, isMain: false)
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// What the history keeps: the capture, with launching turned off.
    private func recorded(_ layout: SavedWorkspaceLayout) -> SavedWorkspaceLayout {
        var layout = layout
        for index in layout.applications.indices {
            layout.applications[index].launchIfNeeded = false
        }
        return layout
    }

    func testUndoNeverLaunchesAppsQuitSinceTheSnapshot() throws {
        var history = UndoSnapshotHistory()
        history.record(
            capture([Fixtures.app("Editor"), Fixtures.app("Chat")]),
            beforeApplying: "Coding",
            at: start
        )
        let snapshot = try XCTUnwrap(history.takeForUndo(for: connected, at: start.addingTimeInterval(5)))
        XCTAssertTrue(snapshot.applications.allSatisfy { !$0.launchIfNeeded })

        // Chat was quit after the apply: undo arranges Editor only.
        let toApply = snapshot.skippingApplicationsNotToLaunch(isRunning: { $0 == "com.example.editor" })
        XCTAssertEqual(toApply.applications.map(\.applicationName), ["Editor"])
    }

    private func capture(
        _ apps: [SavedApplicationLayout] = [Fixtures.app("Editor")],
        on displays: [ConnectedDisplay]? = nil
    ) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(
            name: "",
            applications: apps,
            activeSpaces: [],
            displays: (displays ?? [laptop, monitor]).map {
                SavedDisplay(identifier: $0.identifier, isBuiltIn: $0.isBuiltIn)
            }
        )
    }

    private var connected: [ConnectedDisplay] { [laptop, monitor] }

    // MARK: - Recording

    func testStartsWithNothingToUndo() {
        let history = UndoSnapshotHistory()
        XCTAssertNil(history.snapshot)
        XCTAssertEqual(history.availability(for: connected, at: start), .nothingToUndo)
        XCTAssertFalse(history.availability(for: connected, at: start).isAvailable)
        XCTAssertNil(history.availability(for: connected, at: start).layoutName)
    }

    func testRecordMakesUndoAvailableUnderAppliedLayoutName() {
        var history = UndoSnapshotHistory()
        let before = capture()
        history.record(before, beforeApplying: "Coding", at: start)

        let availability = history.availability(for: connected, at: start)
        XCTAssertEqual(availability, .available(layoutName: "Coding"))
        XCTAssertTrue(availability.isAvailable)
        XCTAssertEqual(availability.layoutName, "Coding")
        XCTAssertEqual(history.snapshot?.layout, recorded(before))
        XCTAssertEqual(history.snapshot?.takenAt, start)
    }

    func testNewApplyReplacesEarlierSnapshot() {
        var history = UndoSnapshotHistory()
        history.record(capture([Fixtures.app("Old")]), beforeApplying: "Coding", at: start)
        let newer = capture([Fixtures.app("New")])
        history.record(newer, beforeApplying: "Writing", at: start.addingTimeInterval(60))

        XCTAssertEqual(history.availability(for: connected, at: start.addingTimeInterval(61)),
                       .available(layoutName: "Writing"))
        XCTAssertEqual(history.takeForUndo(for: connected, at: start.addingTimeInterval(61)), recorded(newer))
    }

    func testNewSnapshotRestartsExpiry() {
        var history = UndoSnapshotHistory(lifetime: 100)
        history.record(capture(), beforeApplying: "A", at: start)
        history.record(capture(), beforeApplying: "B", at: start.addingTimeInterval(90))
        XCTAssertTrue(history.availability(for: connected, at: start.addingTimeInterval(150)).isAvailable)
    }

    // MARK: - Empty captures

    func testEmptyCaptureLeavesNoUndo() {
        var history = UndoSnapshotHistory()
        history.record(capture([]), beforeApplying: "Coding", at: start)
        XCTAssertNil(history.snapshot)
        XCTAssertEqual(history.availability(for: connected, at: start), .nothingToUndo)
        XCTAssertNil(history.takeForUndo(for: connected, at: start))
    }

    func testEmptyCaptureDropsOlderSnapshotInsteadOfUndoingTwoApplies() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        history.record(capture([]), beforeApplying: "Writing", at: start.addingTimeInterval(10))
        XCTAssertEqual(history.availability(for: connected, at: start.addingTimeInterval(10)), .nothingToUndo)
    }

    // MARK: - Expiry

    func testDefaultLifetimeIsThirtyMinutes() {
        XCTAssertEqual(UndoSnapshotHistory.defaultLifetime, 30 * 60)
        XCTAssertEqual(UndoSnapshotHistory().lifetime, 30 * 60)
    }

    func testAvailableJustBeforeExpiry() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        let justBefore = start.addingTimeInterval(UndoSnapshotHistory.defaultLifetime - 1)
        XCTAssertEqual(history.availability(for: connected, at: justBefore), .available(layoutName: "Coding"))
        XCTAssertNotNil(history.takeForUndo(for: connected, at: justBefore))
    }

    func testExpiredExactlyAtLifetime() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        let boundary = start.addingTimeInterval(UndoSnapshotHistory.defaultLifetime)
        XCTAssertEqual(history.availability(for: connected, at: boundary), .expired)
    }

    func testExpiredJustAfterLifetime() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        let justAfter = start.addingTimeInterval(UndoSnapshotHistory.defaultLifetime + 1)
        XCTAssertEqual(history.availability(for: connected, at: justAfter), .expired)
        XCTAssertFalse(history.availability(for: connected, at: justAfter).isAvailable)
        XCTAssertNil(history.availability(for: connected, at: justAfter).layoutName)
    }

    func testTakingExpiredSnapshotReturnsNothingAndDropsIt() {
        var history = UndoSnapshotHistory(lifetime: 60)
        history.record(capture(), beforeApplying: "Coding", at: start)
        XCTAssertNil(history.takeForUndo(for: connected, at: start.addingTimeInterval(61)))
        XCTAssertNil(history.snapshot)
        XCTAssertEqual(history.availability(for: connected, at: start), .nothingToUndo)
    }

    func testCustomLifetimeIsHonoured() {
        var history = UndoSnapshotHistory(lifetime: 5)
        history.record(capture(), beforeApplying: "Coding", at: start)
        XCTAssertTrue(history.availability(for: connected, at: start.addingTimeInterval(4.9)).isAvailable)
        XCTAssertEqual(history.availability(for: connected, at: start.addingTimeInterval(5)), .expired)
    }

    // MARK: - Undo consumes the snapshot

    func testUndoReturnsSnapshotAndClearsIt() {
        var history = UndoSnapshotHistory()
        let before = capture()
        history.record(before, beforeApplying: "Coding", at: start)

        XCTAssertEqual(history.takeForUndo(for: connected, at: start.addingTimeInterval(5)), recorded(before))
        XCTAssertNil(history.snapshot)
        XCTAssertEqual(history.availability(for: connected, at: start.addingTimeInterval(5)), .nothingToUndo)
    }

    func testSecondUndoDoesNothing() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        XCTAssertNotNil(history.takeForUndo(for: connected, at: start))
        XCTAssertNil(history.takeForUndo(for: connected, at: start))
    }

    func testClearForgetsSnapshot() {
        var history = UndoSnapshotHistory()
        history.record(capture(), beforeApplying: "Coding", at: start)
        history.clear()
        XCTAssertEqual(history.availability(for: connected, at: start), .nothingToUndo)
    }

    // MARK: - Displays

    func testSameDisplaysInOtherOrderStillAllowUndo() {
        var history = UndoSnapshotHistory()
        history.record(capture(on: [laptop, monitor]), beforeApplying: "Coding", at: start)
        XCTAssertTrue(history.availability(for: [monitor, laptop], at: start).isAvailable)
    }

    func testUnpluggedDisplayRefusesUndo() {
        var history = UndoSnapshotHistory()
        history.record(capture(on: [laptop, monitor]), beforeApplying: "Coding", at: start)
        let availability = history.availability(for: [laptop], at: start)
        XCTAssertEqual(availability, .displaysChanged(layoutName: "Coding"))
        XCTAssertFalse(availability.isAvailable)
        XCTAssertEqual(availability.layoutName, "Coding")
    }

    func testSwappedMonitorWithSameArrangementRefusesUndo() {
        // `.sameArrangement` is good enough for saved layouts, not for undo:
        // the previous positions belonged to the other monitor.
        var history = UndoSnapshotHistory()
        history.record(capture(on: [laptop, monitor]), beforeApplying: "Coding", at: start)
        XCTAssertEqual(history.availability(for: [laptop, otherMonitor], at: start),
                       .displaysChanged(layoutName: "Coding"))
    }

    func testRefusedUndoKeepsSnapshotUntilDisplaysReturn() {
        var history = UndoSnapshotHistory()
        let before = capture(on: [laptop, monitor])
        history.record(before, beforeApplying: "Coding", at: start)

        XCTAssertNil(history.takeForUndo(for: [laptop], at: start.addingTimeInterval(1)))
        XCTAssertNotNil(history.snapshot)
        XCTAssertEqual(history.takeForUndo(for: [laptop, monitor], at: start.addingTimeInterval(2)), recorded(before))
    }

    func testCaptureWithoutDisplayInfoIsNeverUndoable() {
        var history = UndoSnapshotHistory()
        history.record(capture(on: []), beforeApplying: "Coding", at: start)
        XCTAssertEqual(history.availability(for: connected, at: start), .displaysChanged(layoutName: "Coding"))
        XCTAssertNil(history.takeForUndo(for: connected, at: start))
    }

    func testExpiryWinsOverDisplayChange() {
        var history = UndoSnapshotHistory(lifetime: 60)
        history.record(capture(), beforeApplying: "Coding", at: start)
        XCTAssertEqual(history.availability(for: [laptop], at: start.addingTimeInterval(120)), .expired)
    }

    // MARK: - Applying the snapshot

    func testUndoSnapshotNeverAsksForNewDesktops() {
        // A capture only refers to desktops that existed when it was taken,
        // and applying a layout never removes desktops, so undo creates none.
        let before = SavedWorkspaceLayout(
            name: "",
            applications: [
                SavedApplicationLayout(
                    bundleIdentifier: "com.example.editor", applicationName: "Editor",
                    screenIndex: 0, displayIdentifier: "LAPTOP", spaceIndex: 1,
                    frame: NormalizedRect(x: 0, y: 0, width: 1, height: 1)
                ),
            ],
            activeSpaces: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "LAPTOP", spaceIndex: 1)],
            displays: [SavedDisplay(identifier: "LAPTOP", isBuiltIn: true)]
        )
        // The undone layout may have added a third desktop meanwhile.
        for desktops in [2, 3] {
            let plan = ApplyPlan(
                layout: before,
                displays: [DisplaySnapshot(identifier: "LAPTOP", isMain: true, desktopCount: desktops)]
            )
            XCTAssertEqual(plan.desktopsToCreate, [:])
            XCTAssertEqual(plan.layout.applications.first?.spaceIndex, 1)
        }
    }
}
