import XCTest
@testable import DesksetCore

final class LayoutStatusSummaryTests: XCTestCase {
    private let laptop = ConnectedDisplay(identifier: "LAPTOP", isBuiltIn: true, isMain: true)
    private let left = ConnectedDisplay(identifier: "LEFT", isBuiltIn: false, isMain: false)
    private let right = ConnectedDisplay(identifier: "RIGHT", isBuiltIn: false, isMain: false)

    private func layout(
        displays: [ConnectedDisplay],
        apps: [SavedApplicationLayout] = [Fixtures.app("Editor")]
    ) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(
            name: "Layout",
            applications: apps,
            activeSpaces: [],
            displays: displays.map { SavedDisplay(identifier: $0.identifier, isBuiltIn: $0.isBuiltIn) }
        )
    }

    private func legacyLayout(apps: [SavedApplicationLayout]) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(name: "Legacy", applications: apps, activeSpaces: [])
    }

    // MARK: Fits

    func testFittingLayoutShowsAppAndDisplayCounts() {
        let apps = ["A", "B", "C", "D", "E", "F"].map { Fixtures.app($0) }
        let summary = LayoutStatusSummary(
            layout: layout(displays: [left, laptop, right], apps: apps),
            connected: [left, laptop, right]
        )
        XCTAssertTrue(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .contents(applications: 6, displays: 3))
        XCTAssertEqual(summary.displayCount, 3)
        XCTAssertNil(summary.callout)
    }

    func testEveryApplicableMatchFits() {
        for match in [DisplayMatch.exact, .sameArrangement, .sameCount, .enoughDisplays] {
            let summary = LayoutStatusSummary(applicationCount: 2, requiredDisplayCount: 2, match: match)
            XCTAssertTrue(summary.fitsDisplays, "\(match)")
            XCTAssertEqual(summary.subtitle, .contents(applications: 2, displays: 2), "\(match)")
            XCTAssertNil(summary.callout, "\(match)")
        }
    }

    func testSingularCountsArePassedThrough() {
        let summary = LayoutStatusSummary(layout: layout(displays: [laptop]), connected: [laptop])
        XCTAssertEqual(summary.subtitle, .contents(applications: 1, displays: 1))
    }

    func testOtherMonitorsWithSameCountStillFit() {
        let summary = LayoutStatusSummary(layout: layout(displays: [laptop, left]), connected: [laptop, right])
        XCTAssertTrue(summary.fitsDisplays)
    }

    // MARK: Doesn't fit

    func testTooFewDisplaysNeedsMoreAndShowsCallout() {
        let summary = LayoutStatusSummary(
            layout: layout(displays: [left, laptop, right]),
            connected: [laptop]
        )
        XCTAssertFalse(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .needsDisplays(required: 3))
        XCTAssertEqual(summary.callout, .init(requiredDisplays: 3, connectedDisplays: 1))
        XCTAssertEqual(summary.displayCount, 3)
    }

    func testTooManyDisplaysAlsoDoesNotFitWithSingularRequirement() {
        let summary = LayoutStatusSummary(layout: layout(displays: [laptop]), connected: [left, laptop])
        XCTAssertFalse(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .needsDisplays(required: 1))
        XCTAssertEqual(summary.callout, .init(requiredDisplays: 1, connectedDisplays: 2))
    }

    func testNoConnectedDisplays() {
        let summary = LayoutStatusSummary(layout: layout(displays: [laptop]), connected: [])
        XCTAssertFalse(summary.fitsDisplays)
        XCTAssertEqual(summary.callout, .init(requiredDisplays: 1, connectedDisplays: 0))
    }

    // MARK: Zero apps

    func testZeroAppsStillCountsOneDisplay() {
        let summary = LayoutStatusSummary(applicationCount: 0, requiredDisplayCount: 0, match: .enoughDisplays)
        XCTAssertTrue(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .contents(applications: 0, displays: 1))
        XCTAssertEqual(summary.displayCount, 1)
    }

    func testZeroAppsOnSavedDisplaysKeepsTheirCount() {
        let summary = LayoutStatusSummary(layout: layout(displays: [laptop, left], apps: []), connected: [laptop, left])
        XCTAssertEqual(summary.subtitle, .contents(applications: 0, displays: 2))
    }

    func testNegativeInputsAreClamped() {
        let summary = LayoutStatusSummary(
            applicationCount: -1,
            requiredDisplayCount: -1,
            match: .mismatch(required: 0, connected: -2)
        )
        XCTAssertEqual(summary.subtitle, .needsDisplays(required: 1))
        XCTAssertEqual(summary.callout, .init(requiredDisplays: 1, connectedDisplays: 0))
        XCTAssertEqual(summary.displayCount, 1)
    }

    // MARK: Legacy layouts (no saved displays)

    func testLegacyLayoutFitsWhenEnoughDisplaysAreConnected() {
        let legacy = legacyLayout(apps: [Fixtures.app("A", screen: 0), Fixtures.app("B", screen: 1)])
        let summary = LayoutStatusSummary(layout: legacy, connected: [laptop, left, right])
        XCTAssertTrue(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .contents(applications: 2, displays: 2))
    }

    func testLegacyLayoutNeedsDisplaysItsWindowsWereOn() {
        let legacy = legacyLayout(apps: [Fixtures.app("A", screen: 2)])
        let summary = LayoutStatusSummary(layout: legacy, connected: [laptop])
        XCTAssertFalse(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .needsDisplays(required: 3))
        XCTAssertEqual(summary.callout, .init(requiredDisplays: 3, connectedDisplays: 1))
    }

    func testLegacyLayoutWithoutAppsFitsAnySetup() {
        let summary = LayoutStatusSummary(layout: legacyLayout(apps: []), connected: [laptop])
        XCTAssertTrue(summary.fitsDisplays)
        XCTAssertEqual(summary.subtitle, .contents(applications: 0, displays: 1))
    }
}

final class RelativeUpdateDateTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let english = Locale(identifier: "en_US")

    func testUnderAMinuteIsJustNow() {
        XCTAssertNil(RelativeUpdateDate.description(for: now, relativeTo: now))
        XCTAssertNil(RelativeUpdateDate.description(for: now.addingTimeInterval(-59), relativeTo: now))
    }

    func testFutureDateIsJustNow() {
        XCTAssertNil(RelativeUpdateDate.description(for: now.addingTimeInterval(3600), relativeTo: now))
    }

    func testMinutesAgo() {
        XCTAssertEqual(
            RelativeUpdateDate.description(for: now.addingTimeInterval(-5 * 60), relativeTo: now, locale: english),
            "5 minutes ago"
        )
    }

    func testWeeksAgo() {
        XCTAssertEqual(
            RelativeUpdateDate.description(for: now.addingTimeInterval(-15 * 86_400), relativeTo: now, locale: english),
            "2 weeks ago"
        )
    }

    func testTurkish() {
        let text = RelativeUpdateDate.description(
            for: now.addingTimeInterval(-15 * 86_400),
            relativeTo: now,
            locale: Locale(identifier: "tr_TR")
        )
        XCTAssertEqual(text, "2 hafta önce")
    }
}
