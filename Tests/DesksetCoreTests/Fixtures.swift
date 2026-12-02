import Foundation
@testable import DesksetCore

enum Fixtures {
    static func app(
        _ name: String,
        screen: Int = 0,
        space: Int = 0,
        frame: NormalizedRect = NormalizedRect(x: 0, y: 0, width: 1, height: 1),
        launchIfNeeded: Bool = true
    ) -> SavedApplicationLayout {
        SavedApplicationLayout(
            bundleIdentifier: "com.example.\(name.lowercased())",
            applicationName: name,
            screenIndex: screen,
            displayIdentifier: "",
            spaceIndex: space,
            frame: frame,
            launchIfNeeded: launchIfNeeded
        )
    }

    static func snapshot(_ apps: [SavedApplicationLayout] = [app("Editor")]) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(name: "snapshot", applications: apps, activeSpaces: [])
    }

    static func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("layouts.json")
    }

    static let cmdOptW = KeyCombo(
        keyCode: 13,
        modifiers: KeyCombo.Modifier.command | KeyCombo.Modifier.option
    )
}
