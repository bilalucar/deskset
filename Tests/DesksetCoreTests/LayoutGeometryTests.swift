import CoreGraphics
import XCTest
@testable import DesksetCore

final class LayoutGeometryTests: XCTestCase {
    func testLeftHalf() {
        let screen = CGRect(x: 100, y: 20, width: 2000, height: 1000)
        let layout = NormalizedRect(x: 0, y: 0, width: 0.5, height: 1)

        XCTAssertEqual(
            layout.frame(in: screen),
            CGRect(x: 100, y: 20, width: 1000, height: 1000)
        )
    }

    func testRightHalf() {
        let screen = CGRect(x: -1920, y: 24, width: 1920, height: 1056)
        let layout = NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1)

        XCTAssertEqual(
            layout.frame(in: screen),
            CGRect(x: -960, y: 24, width: 960, height: 1056)
        )
    }
}
