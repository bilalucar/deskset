import Foundation
import XCTest
@testable import DesksetCore

final class SavedWorkspaceLayoutTests: XCTestCase {
    func testRoundTripsThroughJSONIncludingShortcut() throws {
        let layout = SavedWorkspaceLayout(
            name: "Focus",
            applications: [Fixtures.app("Editor")],
            activeSpaces: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "Main", spaceIndex: 1)],
            shortcut: Fixtures.cmdOptW
        )
        let data = try JSONEncoder().encode(layout)
        XCTAssertEqual(try JSONDecoder().decode(SavedWorkspaceLayout.self, from: data), layout)
    }

    func testDecodesFilesWrittenBeforeShortcutsExisted() throws {
        let json = """
        {"id":"7F1C6F7E-8E43-4C2B-9D53-0A0B1C2D3E4F","name":"Old","updatedAt":700000000,
         "applications":[],"activeSpaces":[]}
        """
        let layout = try JSONDecoder().decode(SavedWorkspaceLayout.self, from: Data(json.utf8))
        XCTAssertEqual(layout.name, "Old")
        XCTAssertNil(layout.shortcut)
    }

    func testApplicationsWrittenBeforeLaunchOptionExistedStillLaunch() throws {
        let json = """
        {"name":"Old","activeSpaces":[],"applications":[
          {"bundleIdentifier":"com.example.editor","applicationName":"Editor","screenIndex":0,
           "displayIdentifier":"Main","spaceIndex":1,"frame":{"x":0,"y":0,"width":0.5,"height":1}}
        ]}
        """
        let layout = try JSONDecoder().decode(SavedWorkspaceLayout.self, from: Data(json.utf8))
        XCTAssertEqual(layout.applications.count, 1)
        XCTAssertTrue(layout.applications[0].launchIfNeeded)
        XCTAssertEqual(layout.applications[0].spaceIndex, 1)
        XCTAssertEqual(layout.applications[0].frame.width, 0.5)
    }

    func testLaunchIfNeededFalseRoundTrips() throws {
        let layout = Fixtures.snapshot([
            Fixtures.app("Editor", launchIfNeeded: false),
            Fixtures.app("Browser")
        ])
        let data = try JSONEncoder().encode(layout)
        let decoded = try JSONDecoder().decode(SavedWorkspaceLayout.self, from: data)
        XCTAssertEqual(decoded, layout)
        XCTAssertEqual(decoded.applications.map(\.launchIfNeeded), [false, true])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"launchIfNeeded\":false"))
    }

    func testNormalizedFrameCanBeCapturedAndRestored() {
        let screen = CGRect(x: 100, y: 50, width: 1_200, height: 800)
        let original = CGRect(x: 700, y: 50, width: 600, height: 800)
        XCTAssertEqual(NormalizedRect(frame: original, in: screen).frame(in: screen), original)
    }

    func testIncludingApplicationsKeepsOnlySelectedWindowsAndPreservesDisplayConfiguration() {
        let editor = Fixtures.app("Editor", space: 1)
        let terminal = Fixtures.app("Terminal", screen: 1, launchIfNeeded: false)
        let layout = SavedWorkspaceLayout(
            name: "Focus",
            applications: [editor, Fixtures.app("Browser"), terminal],
            activeSpaces: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "Laptop", spaceIndex: 1)],
            displays: [
                SavedDisplay(identifier: "Laptop", isBuiltIn: true),
                SavedDisplay(identifier: "External", isBuiltIn: false)
            ]
        )

        var expected = layout
        expected.applications = [editor, terminal]
        XCTAssertEqual(layout.includingApplications([terminal.bundleIdentifier, editor.bundleIdentifier]), expected)
        XCTAssertTrue(layout.includingApplications([]).applications.isEmpty)
    }

    func testReplacingWindowsKeepsUnselectedOutAndClosedAppsInPlace() {
        let layout = SavedWorkspaceLayout(
            name: "Focus",
            applications: [Fixtures.app("Editor"), Fixtures.app("Mail", space: 2), Fixtures.app("Notes")],
            activeSpaces: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "Old", spaceIndex: 2)],
            displays: [SavedDisplay(identifier: "Old", isBuiltIn: true)]
        )
        let movedEditor = Fixtures.app("Editor", space: 1)
        let capture = SavedWorkspaceLayout(
            name: "snapshot",
            applications: [movedEditor, Fixtures.app("Notes", space: 3), Fixtures.app("Browser")],
            activeSpaces: [SavedActiveSpace(screenIndex: 0, displayIdentifier: "New", spaceIndex: 1)],
            displays: [SavedDisplay(identifier: "New", isBuiltIn: true)]
        )

        // Notes is open but unchecked, Browser isn't part of the layout,
        // and Mail is closed so it keeps its saved desktop.
        let replaced = layout.replacingWindows(with: capture, selected: [movedEditor.bundleIdentifier])
        XCTAssertEqual(replaced.id, layout.id)
        XCTAssertEqual(replaced.name, "Focus")
        XCTAssertEqual(replaced.applications, [movedEditor, Fixtures.app("Mail", space: 2)])
        XCTAssertEqual(replaced.activeSpaces, capture.activeSpaces)
        XCTAssertEqual(replaced.displays, capture.displays)
    }

    func testGroupsAreOrderedByScreenThenDesktopThenPosition() {
        let layout = SavedWorkspaceLayout(
            name: "Mixed",
            applications: [
                Fixtures.app("Right", screen: 1, space: 0, frame: NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1)),
                Fixtures.app("Second", screen: 0, space: 1),
                Fixtures.app("Left", screen: 1, space: 0, frame: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1)),
                Fixtures.app("First", screen: 0, space: 0)
            ],
            activeSpaces: []
        )

        XCTAssertEqual(layout.groups.map(\.key), [
            .init(screenIndex: 0, spaceIndex: 0),
            .init(screenIndex: 0, spaceIndex: 1),
            .init(screenIndex: 1, spaceIndex: 0)
        ])
        XCTAssertEqual(layout.groups[2].applications.map(\.applicationName), ["Left", "Right"])
        XCTAssertEqual(layout.screenCount, 2)
        XCTAssertEqual(layout.requiredDesktopCount, 2)
    }
}
