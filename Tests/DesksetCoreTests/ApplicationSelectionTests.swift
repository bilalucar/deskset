import XCTest
@testable import DesksetCore

final class ApplicationSelectionTests: XCTestCase {
    func testNewLayoutChecksEveryAppUntilTheSelectionIsNarrowed() {
        var selection = ApplicationSelection()
        selection.update(captured: ["a", "b"])
        XCTAssertEqual(selection.included, ["a", "b"])

        // Untouched: apps opened since the last capture are checked too.
        selection.update(captured: ["a", "b", "c"])
        XCTAssertEqual(selection.included, ["a", "b", "c"])

        // Narrowed: closed apps drop out, newly opened ones stay unchecked.
        selection.set("b", included: false)
        selection.update(captured: ["a", "c", "d"])
        XCTAssertEqual(selection.included, ["a", "c"])

        selection.selectAll()
        selection.update(captured: ["a", "c", "d", "e"])
        XCTAssertEqual(selection.included, ["a", "c", "d", "e"])
    }

    func testReplacingChecksOnlyTheLayoutsApps() {
        var selection = ApplicationSelection(preferred: ["a", "b"])
        selection.update(captured: ["a", "c"])
        XCTAssertEqual(selection.included, ["a"])

        // A layout app opened later is checked; another new app is not.
        selection.set("a", included: false)
        selection.update(captured: ["a", "b", "c", "d"])
        XCTAssertEqual(selection.included, ["b"])
    }

    func testIgnoresAppsThatWereNotCaptured() {
        var selection = ApplicationSelection()
        selection.update(captured: ["a"])
        selection.set("z", included: true)
        XCTAssertEqual(selection.included, ["a"])
        selection.clear()
        XCTAssertTrue(selection.included.isEmpty)
    }
}
