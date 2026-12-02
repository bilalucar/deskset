import Foundation
import XCTest
@testable import DesksetCore

final class DiagnosticReportTests: XCTestCase {
    private let secretDisplayID = "37D8832A-2D66-02CA-B9F7-8F30A301B230"
    private let otherDisplayID = "SERIAL-ZX81-PRIVATE-MONITOR"

    private func fixture() -> DiagnosticInfo {
        let withShortcut = SavedWorkspaceLayout(
            name: "Secret Project Falcon",
            applications: [
                SavedApplicationLayout(
                    bundleIdentifier: "com.acme.confidentialeditor",
                    applicationName: "Confidential Editor",
                    screenIndex: 0,
                    displayIdentifier: secretDisplayID,
                    spaceIndex: 2,
                    frame: NormalizedRect(x: 0, y: 0, width: 1, height: 1)
                ),
                SavedApplicationLayout(
                    bundleIdentifier: "com.acme.privatemail",
                    applicationName: "Private Mail",
                    screenIndex: 1,
                    displayIdentifier: otherDisplayID,
                    spaceIndex: 0,
                    frame: NormalizedRect(x: 0, y: 0, width: 1, height: 1)
                )
            ],
            activeSpaces: [
                SavedActiveSpace(screenIndex: 0, displayIdentifier: secretDisplayID, spaceIndex: 2)
            ],
            shortcut: Fixtures.cmdOptW,
            displays: [
                SavedDisplay(identifier: secretDisplayID, isBuiltIn: true),
                SavedDisplay(identifier: otherDisplayID, isBuiltIn: false)
            ]
        )
        let threeDisplays = SavedWorkspaceLayout(
            name: "Holiday Plans Zebra",
            applications: [Fixtures.app("Mystery Browser")],
            activeSpaces: [],
            displays: [
                SavedDisplay(identifier: "A", isBuiltIn: false),
                SavedDisplay(identifier: "B", isBuiltIn: false),
                SavedDisplay(identifier: "C", isBuiltIn: false)
            ]
        )
        return DiagnosticInfo(
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            appVersion: "1.0.0",
            appBuild: "42",
            macOSVersion: "Version 15.1 (Build 24B83)",
            architecture: "arm64",
            accessibilityTrusted: true,
            unmetRequirements: [.fixedSpaceOrder],
            privateSpacesAPIAvailable: false,
            displays: [
                .init(identifier: secretDisplayID, width: 1512, height: 982, scale: 2, isBuiltIn: true, isMain: true),
                .init(identifier: otherDisplayID, width: 2560, height: 1440, scale: 1, isBuiltIn: false, isMain: false)
            ],
            layouts: [withShortcut, threeDisplays],
            backupCount: 3
        )
    }

    func testStableFormatting() {
        let expected = """
        Deskset diagnostic info
        Generated: 2027-01-15T08:00:00Z

        App: 1.0.0 (42)
        macOS: Version 15.1 (Build 24B83)
        Architecture: arm64
        Accessibility trusted: yes
        Unmet Mission Control requirements: fixedSpaceOrder
        Private Spaces API available: no

        Displays: 2
          1. 1512x982 pt @2x, built-in, main
          2. 2560x1440 pt @1x

        Layouts: 2
          1. apps 2, displays 2, desktops 3, shortcut yes, fits now exact
          2. apps 1, displays 3, desktops 1, shortcut no, fits now no
        Backups: 3

        """
        XCTAssertEqual(DiagnosticReport.make(fixture()), expected)
    }

    func testContainsExpectedFields() {
        let report = DiagnosticReport.make(fixture())
        for field in [
            "App: ", "macOS: ", "Architecture: ", "Accessibility trusted: ",
            "Unmet Mission Control requirements: ", "Private Spaces API available: ",
            "Displays: 2", "Layouts: 2", "Backups: 3"
        ] {
            XCTAssertTrue(report.contains(field), "missing \(field)")
        }
    }

    func testLeavesOutNamesAndIdentifiers() {
        let report = DiagnosticReport.make(fixture()).lowercased()
        let secrets = [
            "Secret Project Falcon", "Holiday Plans Zebra",
            "Confidential Editor", "Private Mail", "Mystery Browser",
            "com.acme", "com.example",
            secretDisplayID, otherDisplayID, "37D8832A", "ZX81"
        ]
        for secret in secrets {
            XCTAssertFalse(report.contains(secret.lowercased()), "report leaks \(secret)")
        }
        XCTAssertFalse(report.contains("falcon"))
        XCTAssertFalse(report.contains("zebra"))
    }

    func testLeavesOutDisplayNames() {
        var info = fixture()
        info.layouts = info.layouts.map { layout in
            var named = layout
            named.displays = layout.displays.enumerated().map { index, display in
                SavedDisplay(
                    identifier: display.identifier,
                    isBuiltIn: display.isBuiltIn,
                    name: index == 0 ? "Alex's Studio Display" : "Kitchen LG UltraFine \(index)",
                    visibleWidth: 1512,
                    visibleHeight: 945
                )
            }
            return named
        }
        let report = DiagnosticReport.make(info).lowercased()
        for secret in ["Alex", "Studio Display", "Kitchen", "UltraFine"] {
            XCTAssertFalse(report.contains(secret.lowercased()), "report leaks \(secret)")
        }
        // Names don't change how layouts are described either.
        XCTAssertEqual(DiagnosticReport.make(info), DiagnosticReport.make(fixture()))
    }

    func testEmptyStateAndFractionalScale() {
        var info = fixture()
        info.layouts = []
        info.unmetRequirements = []
        info.displays = [
            .init(identifier: "X", width: 1440, height: 900, scale: 1.5, isBuiltIn: false, isMain: true)
        ]
        let report = DiagnosticReport.make(info)
        XCTAssertTrue(report.contains("Unmet Mission Control requirements: none\n"))
        XCTAssertTrue(report.contains("  1. 1440x900 pt @1.50x, main\n"))
        XCTAssertTrue(report.contains("Layouts: 0\nBackups: 3\n"))
    }

    func testOutputIsDeterministic() {
        XCTAssertEqual(DiagnosticReport.make(fixture()), DiagnosticReport.make(fixture()))
    }
}
