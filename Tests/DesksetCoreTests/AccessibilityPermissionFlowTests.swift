import XCTest
@testable import DesksetCore

final class AccessibilityPermissionFlowTests: XCTestCase {
    func testRepeatedLayoutRequestsDoNotPromptRepeatedly() {
        var flow = AccessibilityPermissionFlow()

        XCTAssertEqual(flow.applicationStarted(isTrusted: false), .requestPermission)
        XCTAssertEqual(flow.layoutRequested(isTrusted: false), .waitForPermission)
        XCTAssertEqual(flow.layoutRequested(isTrusted: false), .waitForPermission)
    }

    func testPendingLayoutRunsWhenPermissionBecomesTrusted() {
        var flow = AccessibilityPermissionFlow()

        XCTAssertEqual(flow.applicationStarted(isTrusted: false), .requestPermission)
        XCTAssertEqual(flow.layoutRequested(isTrusted: false), .waitForPermission)
        XCTAssertEqual(flow.trustChanged(isTrusted: true), .applyLayout)
        XCTAssertEqual(flow.trustChanged(isTrusted: true), .ready)
    }
}
