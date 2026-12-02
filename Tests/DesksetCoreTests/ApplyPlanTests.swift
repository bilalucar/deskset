import XCTest
@testable import DesksetCore

final class ApplyPlanTests: XCTestCase {
    private let left = DisplaySnapshot(identifier: "LEFT-UUID", isMain: false, desktopCount: 2)
    private let main = DisplaySnapshot(identifier: "MAIN-UUID", isMain: true, desktopCount: 2)
    private let laptop = DisplaySnapshot(identifier: "LAPTOP-UUID", isMain: false, desktopCount: 2)

    private func app(
        _ name: String,
        display: String,
        screen: Int,
        space: Int
    ) -> SavedApplicationLayout {
        SavedApplicationLayout(
            bundleIdentifier: "com.example.\(name)",
            applicationName: name,
            screenIndex: screen,
            displayIdentifier: display,
            spaceIndex: space,
            frame: NormalizedRect(x: 0, y: 0, width: 1, height: 1)
        )
    }

    private func layout(
        _ apps: [SavedApplicationLayout],
        active: [SavedActiveSpace] = []
    ) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(name: "t", applications: apps, activeSpaces: active)
    }

    // The reported bug: applying twice must not add desktops again.
    func testDesktopsThatAlreadyExistAreNotCreated() {
        let saved = layout([
            app("a", display: "MAIN-UUID", screen: 1, space: 0),
            app("b", display: "MAIN-UUID", screen: 1, space: 1)
        ])
        let plan = ApplyPlan(layout: saved, displays: [left, main, laptop])
        XCTAssertEqual(plan.desktopsToCreate, [:])
    }

    func testLegacyMainIdentifierMatchesTheMainDisplay() {
        let saved = layout([app("a", display: "Main", screen: 0, space: 1)])
        let plan = ApplyPlan(layout: saved, displays: [left, main, laptop])
        XCTAssertEqual(plan.layout.applications[0].screenIndex, 1)
        XCTAssertEqual(plan.layout.applications[0].displayIdentifier, "MAIN-UUID")
        XCTAssertEqual(plan.desktopsToCreate, [:])
    }

    func testMissingDesktopsAreRequestedOncePerDisplay() {
        let saved = layout([
            app("a", display: "MAIN-UUID", screen: 1, space: 2),
            app("b", display: "MAIN-UUID", screen: 1, space: 3),
            app("c", display: "MAIN-UUID", screen: 1, space: 2)
        ])
        let plan = ApplyPlan(layout: saved, displays: [left, main, laptop])
        XCTAssertEqual(plan.desktopsToCreate, [1: 4])
    }

    func testUnknownDesktopCountNeverCreatesDesktops() {
        let unknown = DisplaySnapshot(identifier: "MAIN-UUID", isMain: true, desktopCount: nil)
        let saved = layout([app("a", display: "MAIN-UUID", screen: 0, space: 3)])
        let plan = ApplyPlan(layout: saved, displays: [unknown])
        XCTAssertEqual(plan.desktopsToCreate, [:])
        XCTAssertEqual(plan.layout.applications[0].spaceIndex, 0)
    }

    func testAppsThatArentRunningDontCreateDesktops() {
        let saved = layout([app("a", display: "MAIN-UUID", screen: 0, space: 4)])
        let plan = ApplyPlan(layout: saved, displays: [main]) { _ in false }
        XCTAssertEqual(plan.desktopsToCreate, [:])
        XCTAssertEqual(plan.layout.applications[0].spaceIndex, 1)
    }

    func testFallbackToSameIndexWhenDisplayChanged() {
        let saved = layout([app("a", display: "OLD-UUID", screen: 2, space: 0)])
        let plan = ApplyPlan(layout: saved, displays: [left, main, laptop])
        XCTAssertEqual(plan.layout.applications[0].displayIdentifier, "LAPTOP-UUID")
    }

    func testCollapsedScreensClampInsteadOfGrowingDesktops() {
        let saved = layout([app("a", display: "GONE", screen: 2, space: 5)])
        let plan = ApplyPlan(layout: saved, displays: [main])
        XCTAssertEqual(plan.desktopsToCreate, [:])
        XCTAssertEqual(plan.layout.applications[0].screenIndex, 0)
        XCTAssertEqual(plan.layout.applications[0].spaceIndex, 1)
    }

    func testDesktopCountIsCappedAtTheMacOSLimit() {
        let saved = layout([app("a", display: "MAIN-UUID", screen: 0, space: 40)])
        let plan = ApplyPlan(layout: saved, displays: [main])
        XCTAssertEqual(plan.desktopsToCreate, [:])
        XCTAssertEqual(plan.layout.applications[0].spaceIndex, 1)
    }

    func testActiveSpaceCanUseADesktopAnAppWillCreate() {
        let saved = layout(
            [app("a", display: "MAIN-UUID", screen: 0, space: 2)],
            active: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "MAIN-UUID", spaceIndex: 2)]
        )
        let plan = ApplyPlan(layout: saved, displays: [main])
        XCTAssertEqual(plan.desktopsToCreate, [0: 3])
        XCTAssertEqual(plan.layout.activeSpaces[0].spaceIndex, 2)
    }

    func testOnlyOneActiveSpacePerDisplay() {
        let saved = layout([], active: [
            SavedActiveSpace(screenIndex: 0, displayIdentifier: "X", spaceIndex: 0),
            SavedActiveSpace(screenIndex: 1, displayIdentifier: "Y", spaceIndex: 1)
        ])
        let plan = ApplyPlan(layout: saved, displays: [main])
        XCTAssertEqual(plan.layout.activeSpaces.count, 1)
    }

    // MARK: - Apps that must not be launched

    func testPlanKeepsLaunchOption() {
        var quiet = app("a", display: "MAIN-UUID", screen: 0, space: 0)
        quiet.launchIfNeeded = false
        let plan = ApplyPlan(layout: layout([quiet]), displays: [main])
        XCTAssertFalse(plan.layout.applications[0].launchIfNeeded)
    }

    func testAppNotToLaunchIsSkippedWhenNotRunning() {
        let saved = Fixtures.snapshot([
            Fixtures.app("Editor"),
            Fixtures.app("Preview", launchIfNeeded: false)
        ])
        let result = saved.skippingApplicationsNotToLaunch { _ in false }
        XCTAssertEqual(result.applications.map(\.applicationName), ["Editor"])
    }

    func testAppNotToLaunchIsArrangedWhenRunning() {
        let saved = Fixtures.snapshot([
            Fixtures.app("Editor"),
            Fixtures.app("Preview", launchIfNeeded: false)
        ])
        let result = saved.skippingApplicationsNotToLaunch { $0 == "com.example.preview" }
        XCTAssertEqual(result.applications.map(\.applicationName), ["Editor", "Preview"])
    }

    func testAppToLaunchIsKeptWhetherRunningOrNot() {
        let saved = Fixtures.snapshot([Fixtures.app("Editor")])
        XCTAssertEqual(saved.skippingApplicationsNotToLaunch { _ in false }.applications.count, 1)
        XCTAssertEqual(saved.skippingApplicationsNotToLaunch { _ in true }.applications.count, 1)
    }

    func testSkippingKeepsTheRestOfTheLayout() {
        var saved = Fixtures.snapshot([Fixtures.app("Preview", launchIfNeeded: false)])
        saved.activeSpaces = [SavedActiveSpace(screenIndex: 0, displayIdentifier: "X", spaceIndex: 0)]
        saved.shortcut = Fixtures.cmdOptW
        let result = saved.skippingApplicationsNotToLaunch { _ in false }
        XCTAssertTrue(result.applications.isEmpty)
        XCTAssertEqual(result.id, saved.id)
        XCTAssertEqual(result.name, saved.name)
        XCTAssertEqual(result.activeSpaces, saved.activeSpaces)
        XCTAssertEqual(result.shortcut, saved.shortcut)
    }

    func testSkippedAppsDontCreateDesktops() {
        var quiet = app("a", display: "MAIN-UUID", screen: 0, space: 3)
        quiet.launchIfNeeded = false
        let filtered = layout([quiet, app("b", display: "MAIN-UUID", screen: 0, space: 0)])
            .skippingApplicationsNotToLaunch { _ in false }
        let plan = ApplyPlan(layout: filtered, displays: [main])
        XCTAssertEqual(plan.desktopsToCreate, [:])
        XCTAssertEqual(plan.layout.applications.map(\.applicationName), ["b"])
    }
}
