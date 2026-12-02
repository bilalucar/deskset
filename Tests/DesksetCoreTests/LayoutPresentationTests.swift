import CoreGraphics
import Foundation
import XCTest
@testable import DesksetCore

final class LayoutPresentationTests: XCTestCase {
    private let builtIn = SavedDisplay(
        identifier: "LAPTOP", isBuiltIn: true, name: "Built-in Retina Display",
        visibleWidth: 1512, visibleHeight: 945
    )
    private let external = SavedDisplay(
        identifier: "LG", isBuiltIn: false, name: "LG UltraFine",
        visibleWidth: 2560, visibleHeight: 1415
    )

    private func layout(
        _ apps: [SavedApplicationLayout],
        displays: [SavedDisplay] = []
    ) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(name: "Desk", applications: apps, activeSpaces: [], displays: displays)
    }

    // MARK: SavedDisplay

    func testDisplayNameAndSizeSurviveEncoding() throws {
        let decoded = try JSONDecoder().decode(SavedDisplay.self, from: JSONEncoder().encode(external))
        XCTAssertEqual(decoded, external)
        XCTAssertEqual(decoded.name, "LG UltraFine")
        XCTAssertEqual(decoded.visibleWidth, 2560)
        XCTAssertEqual(decoded.visibleHeight, 1415)
    }

    func testOldDisplaysDecodeWithoutNameOrSize() throws {
        let json = #"{"identifier":"ABC","isBuiltIn":true}"#
        let display = try JSONDecoder().decode(SavedDisplay.self, from: Data(json.utf8))
        XCTAssertEqual(display, SavedDisplay(identifier: "ABC", isBuiltIn: true))
        XCTAssertNil(display.name)
        XCTAssertNil(display.aspectRatio)

        let layoutJSON = #"""
        {"name":"Old","applications":[],"activeSpaces":[],
         "displays":[{"identifier":"A","isBuiltIn":true},{"identifier":"B","isBuiltIn":false}]}
        """#
        let old = try JSONDecoder().decode(SavedWorkspaceLayout.self, from: Data(layoutJSON.utf8))
        XCTAssertEqual(old.displays.map(\.identifier), ["A", "B"])
        XCTAssertEqual(old.displays.compactMap(\.name), [])
    }

    func testMatchingIgnoresNameAndSize() {
        let saved = layout(
            [Fixtures.app("Editor")],
            displays: [
                SavedDisplay(identifier: "A", isBuiltIn: true, name: "Old name", visibleWidth: 1, visibleHeight: 1),
                SavedDisplay(identifier: "B", isBuiltIn: false, name: "Other")
            ]
        )
        let unnamed = layout(
            [Fixtures.app("Editor")],
            displays: [SavedDisplay(identifier: "A", isBuiltIn: true), SavedDisplay(identifier: "B", isBuiltIn: false)]
        )
        let same = [
            ConnectedDisplay(identifier: "A", isBuiltIn: true, isMain: true),
            ConnectedDisplay(identifier: "B", isBuiltIn: false, isMain: false)
        ]
        let moved = [
            ConnectedDisplay(identifier: "X", isBuiltIn: true, isMain: true),
            ConnectedDisplay(identifier: "Y", isBuiltIn: false, isMain: false)
        ]
        let swapped = [
            ConnectedDisplay(identifier: "Y", isBuiltIn: false, isMain: true),
            ConnectedDisplay(identifier: "X", isBuiltIn: true, isMain: false)
        ]
        for connected in [same, moved, swapped] {
            XCTAssertEqual(saved.displayMatch(for: connected), unnamed.displayMatch(for: connected))
        }
        XCTAssertEqual(saved.displayMatch(for: same), .exact)
        XCTAssertEqual(saved.displayMatch(for: moved), .sameArrangement)
        XCTAssertEqual(saved.displayMatch(for: swapped), .sameCount)

        var history = UndoSnapshotHistory()
        history.record(saved, beforeApplying: "Desk")
        XCTAssertEqual(history.availability(for: same), .available(layoutName: "Desk"))
    }

    func testAspectRatio() {
        XCTAssertEqual(builtIn.aspectRatio ?? 0, 1.6, accuracy: 0.001)
        XCTAssertNil(SavedDisplay(identifier: "A", isBuiltIn: false, visibleWidth: 100).aspectRatio)
        XCTAssertNil(SavedDisplay(identifier: "A", isBuiltIn: false, visibleWidth: 100, visibleHeight: 0).aspectRatio)
        XCTAssertNil(SavedDisplay(identifier: "A", isBuiltIn: false, visibleWidth: -5, visibleHeight: 10).aspectRatio)
        XCTAssertNil(SavedDisplay(identifier: "A", isBuiltIn: false, visibleWidth: .nan, visibleHeight: 10).aspectRatio)
    }

    // MARK: Display names

    func testDisplayNames() {
        let named = layout([Fixtures.app("A")], displays: [builtIn, external])
        XCTAssertEqual(named.displayName(at: 0), "Built-in Retina Display")
        XCTAssertEqual(named.displayName(at: 1), "LG UltraFine")
        XCTAssertNil(named.displayName(at: 2), "out of range falls back")
        XCTAssertEqual(named.aspectRatio(onScreen: 1) ?? 0, 2560.0 / 1415.0, accuracy: 0.0001)
        XCTAssertNil(named.aspectRatio(onScreen: 5))

        let legacy = layout([Fixtures.app("A")])
        XCTAssertNil(legacy.displayName(at: 0))
        XCTAssertNil(legacy.aspectRatio(onScreen: 0))

        let blank = layout([Fixtures.app("A")], displays: [SavedDisplay(identifier: "A", isBuiltIn: true, name: "  ")])
        XCTAssertNil(blank.displayName(at: 0))
    }

    func testIdenticalMonitorsGetTheirNumber() {
        let twins = layout([Fixtures.app("A")], displays: [
            builtIn,
            SavedDisplay(identifier: "L", isBuiltIn: false, name: "DELL U2720Q"),
            SavedDisplay(identifier: "R", isBuiltIn: false, name: "DELL U2720Q ")
        ])
        XCTAssertEqual(twins.displayName(at: 0), "Built-in Retina Display")
        XCTAssertEqual(twins.displayName(at: 1), "DELL U2720Q (2)")
        XCTAssertEqual(twins.displayName(at: 2), "DELL U2720Q (3)")
    }

    // MARK: Sections

    func testSectionsGroupByDisplayThenDesktop() {
        let apps = [
            Fixtures.app("Slack", screen: 2, frame: NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1)),
            Fixtures.app("Mail", screen: 0, space: 1),
            Fixtures.app("Chrome", screen: 0),
            Fixtures.app("Gather", screen: 2, frame: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1)),
            Fixtures.app("Code", screen: 1),
            Fixtures.app("iTerm2", screen: 1),
            Fixtures.app("AWS VPN", screen: 0, frame: NormalizedRect(x: 0.4, y: 0.3, width: 0.23, height: 0.2))
        ]
        let sections = layout(apps, displays: [builtIn, external]).sections

        XCTAssertEqual(sections.map(\.key), [
            .init(screenIndex: 0, spaceIndex: 0),
            .init(screenIndex: 0, spaceIndex: 1),
            .init(screenIndex: 1, spaceIndex: 0),
            .init(screenIndex: 2, spaceIndex: 0)
        ])
        XCTAssertEqual(sections.map { $0.applications.map(\.applicationName) }, [
            ["Chrome", "AWS VPN"],
            ["Mail"],
            ["Code", "iTerm2"],
            ["Gather", "Slack"]
        ])
        XCTAssertEqual(sections.map(\.showsDesktop), [true, true, false, false])
        XCTAssertEqual(sections.map(\.displayName), ["Built-in Retina Display", "Built-in Retina Display", "LG UltraFine", nil])
        XCTAssertEqual(sections.flatMap(\.applications).count, apps.count)
    }

    func testDesktopCaptionsOnlyForDisplaysWithSeveralDesktops() {
        let saved = layout([
            Fixtures.app("A", screen: 0, space: 0),
            Fixtures.app("B", screen: 0, space: 0),
            Fixtures.app("C", screen: 1, space: 0),
            Fixtures.app("D", screen: 1, space: 2)
        ])
        XCTAssertEqual(saved.screenIndices, [0, 1])
        XCTAssertEqual(saved.desktopIndices(onScreen: 0), [0])
        XCTAssertEqual(saved.desktopIndices(onScreen: 1), [0, 2])
        XCTAssertFalse(saved.showsDesktopCaptions(onScreen: 0))
        XCTAssertTrue(saved.showsDesktopCaptions(onScreen: 1))
        XCTAssertFalse(saved.showsDesktopCaptions(onScreen: 7))
        XCTAssertEqual(layout([]).sections, [])
    }

    func testSingleDesktopThatIsNotTheFirstIsStillCaptioned() {
        let saved = layout([
            Fixtures.app("A", screen: 0, space: 2),
            Fixtures.app("B", screen: 0, space: 2),
            Fixtures.app("C", screen: 1, space: 0)
        ])
        XCTAssertTrue(saved.showsDesktopCaptions(onScreen: 0), "windows go to desktop 3; say so")
        XCTAssertFalse(saved.showsDesktopCaptions(onScreen: 1))
        XCTAssertEqual(saved.sections.map(\.showsDesktop), [true, false])
    }

    // MARK: Preview windows

    func testSmallWindowIsDrawnAboveTheLargeOne() {
        let chrome = Fixtures.app("Chrome")
        let vpn = Fixtures.app("AWS VPN", frame: NormalizedRect(x: 0.4, y: 0.3, width: 0.23, height: 0.2))
        for apps in [[chrome, vpn], [vpn, chrome]] {
            let windows = PreviewWindow.stacked(apps)
            XCTAssertEqual(windows.map { $0.applications.map(\.applicationName) }, [["Chrome"], ["AWS VPN"]])
        }
    }

    func testWindowsWithTheSameFrameShareOneTile() {
        let windows = PreviewWindow.stacked([
            Fixtures.app("Code"),
            Fixtures.app("iTerm2", frame: NormalizedRect(x: 0.01, y: 0.02, width: 0.98, height: 0.97)),
            Fixtures.app("Notes", frame: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1)),
            Fixtures.app("Mail", frame: NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1))
        ])
        XCTAssertEqual(windows.map { $0.applications.map(\.applicationName) }, [["Code", "iTerm2"], ["Notes"], ["Mail"]])
    }

    // MARK: Geometry

    func testUncoveredRectWithoutObstaclesIsTheWholeRect() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        XCTAssertEqual(PreviewGeometry.largestUncoveredRect(in: rect, excluding: []), rect)
        XCTAssertEqual(
            PreviewGeometry.largestUncoveredRect(in: rect, excluding: [CGRect(x: 200, y: 0, width: 10, height: 10)]),
            rect
        )
    }

    func testUncoveredRectAvoidsAWindowOnTop() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 100)
        // Small window in the middle-top: the biggest free part is below it.
        let vpn = CGRect(x: 80, y: 30, width: 46, height: 20)
        let free = PreviewGeometry.largestUncoveredRect(in: rect, excluding: [vpn])
        XCTAssertEqual(free, CGRect(x: 0, y: 50, width: 200, height: 50))
        XCTAssertFalse(free!.intersects(vpn))
    }

    func testUncoveredRectWithSeveralObstacles() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let obstacles = [
            CGRect(x: 0, y: 0, width: 100, height: 40),
            CGRect(x: 60, y: 40, width: 40, height: 60)
        ]
        let free = PreviewGeometry.largestUncoveredRect(in: rect, excluding: obstacles)
        XCTAssertEqual(free, CGRect(x: 0, y: 40, width: 60, height: 60))
        for obstacle in obstacles {
            XCTAssertFalse(free!.intersects(obstacle))
        }
    }

    func testFullyCoveredRectHasNoUncoveredPart() {
        let rect = CGRect(x: 10, y: 10, width: 50, height: 50)
        XCTAssertNil(PreviewGeometry.largestUncoveredRect(in: rect, excluding: [CGRect(x: 0, y: 0, width: 100, height: 100)]))
        XCTAssertNil(PreviewGeometry.largestUncoveredRect(in: .zero, excluding: []))
    }

    func testTileSizeFollowsTheDisplay() {
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: nil, maxWidth: 220, maxHeight: 180), CGSize(width: 220, height: 138))
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: 16.0 / 9.0, maxWidth: 220, maxHeight: 180), CGSize(width: 220, height: 124))
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: 21.0 / 9.0, maxWidth: 220, maxHeight: 180), CGSize(width: 220, height: 94))
        // Portrait: limited by height.
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: 9.0 / 16.0, maxWidth: 220, maxHeight: 180), CGSize(width: 101, height: 180))
        // Nonsense ratios are limited.
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: 100, maxWidth: 200, maxHeight: 180), CGSize(width: 200, height: 50))
        XCTAssertEqual(PreviewGeometry.tileSize(aspectRatio: 0.01, maxWidth: 200, maxHeight: 180), CGSize(width: 90, height: 180))
    }
}
