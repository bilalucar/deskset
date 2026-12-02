import CoreGraphics
import XCTest
@testable import DesksetCore

final class FramePlacementTests: XCTestCase {
    private func placement(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> FramePlacement {
        FramePlacement(NormalizedRect(x: x, y: y, width: width, height: height))
    }

    func testEveryNamedPlacement() {
        let third: CGFloat = 1.0 / 3.0
        let cases: [(NormalizedRect, FramePlacement)] = [
            (NormalizedRect(x: 0, y: 0, width: 1, height: 1), .fullScreen),
            (NormalizedRect(x: 0, y: 0, width: 0.5, height: 1), .leftHalf),
            (NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1), .rightHalf),
            (NormalizedRect(x: 0, y: 0, width: 1, height: 0.5), .topHalf),
            (NormalizedRect(x: 0, y: 0.5, width: 1, height: 0.5), .bottomHalf),
            (NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5), .topLeftQuarter),
            (NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 0.5), .topRightQuarter),
            (NormalizedRect(x: 0, y: 0.5, width: 0.5, height: 0.5), .bottomLeftQuarter),
            (NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5), .bottomRightQuarter),
            (NormalizedRect(x: 0, y: 0, width: third, height: 1), .leftThird),
            (NormalizedRect(x: third, y: 0, width: third, height: 1), .centerThird),
            (NormalizedRect(x: 2 * third, y: 0, width: third, height: 1), .rightThird),
            (NormalizedRect(x: 0, y: 0, width: 2 * third, height: 1), .leftTwoThirds),
            (NormalizedRect(x: third, y: 0, width: 2 * third, height: 1), .rightTwoThirds)
        ]
        for (frame, expected) in cases {
            XCTAssertEqual(FramePlacement(frame), expected, "\(frame)")
        }
        // Every case except custom is reachable.
        XCTAssertEqual(Set(cases.map(\.1)), Set(FramePlacement.allCases).subtracting([.custom]))
    }

    func testRoundedThirdsAsSnappingToolsProduceThem() {
        XCTAssertEqual(placement(0, 0, 0.333, 1), .leftThird)
        XCTAssertEqual(placement(0.333, 0, 0.334, 1), .centerThird)
        XCTAssertEqual(placement(0.667, 0, 0.333, 1), .rightThird)
        XCTAssertEqual(placement(0, 0, 0.667, 1), .leftTwoThirds)
        XCTAssertEqual(placement(0.333, 0, 0.667, 1), .rightTwoThirds)
    }

    func testOtherSizesAreCustom() {
        // The AWS VPN window from the design review.
        XCTAssertEqual(placement(0.4, 0.3, 0.23, 0.2), .custom)
        XCTAssertEqual(placement(0.1, 0.1, 0.8, 0.8), .custom)
        XCTAssertEqual(placement(0, 0, 0.6, 1), .custom)
        XCTAssertEqual(placement(0.25, 0, 0.5, 1), .custom)
        XCTAssertEqual(placement(0, 0, 0.5, 0.9), .custom)
    }

    func testToleranceAllowsMenuBarAndDockInsets() {
        // Just inside ±3% on every edge.
        XCTAssertEqual(placement(0.029, 0.029, 0.942, 0.942), .fullScreen)
        XCTAssertEqual(placement(0, 0.02, 0.5, 0.95), .leftHalf)
        XCTAssertEqual(placement(0.52, 0, 0.48, 0.975), .rightHalf)
        XCTAssertEqual(placement(0, 0, 0.529, 0.471), .topLeftQuarter)
    }

    func testJustOutsideToleranceIsCustom() {
        XCTAssertEqual(placement(0.031, 0, 0.969, 1), .custom)
        XCTAssertEqual(placement(0, 0.031, 1, 0.969), .custom)
        XCTAssertEqual(placement(0, 0, 0.969, 1), .custom)
        XCTAssertEqual(placement(0, 0, 1, 0.969), .custom)
        XCTAssertEqual(placement(0, 0, 0.469, 1), .custom)
        XCTAssertEqual(placement(0, 0, 0.531, 1), .custom)
        XCTAssertEqual(placement(0.5, 0.531, 0.5, 0.469), .custom)
    }

    func testExactlyOnToleranceCounts() {
        XCTAssertEqual(placement(0.03, 0, 0.97, 1), .fullScreen)
        XCTAssertEqual(placement(0, 0, 0.53, 1), .leftHalf)
    }

    func testCustomTolerance() {
        XCTAssertEqual(FramePlacement(NormalizedRect(x: 0, y: 0.05, width: 1, height: 0.95), tolerance: 0.06), .fullScreen)
        XCTAssertEqual(FramePlacement(NormalizedRect(x: 0, y: 0.02, width: 1, height: 0.98), tolerance: 0.01), .custom)
    }

    func testValuesBeyondTheDisplayAreIgnored() {
        // Reaching under the menu bar (negative y) and the Dock (over 1).
        XCTAssertEqual(placement(0, -0.04, 1, 1.04), .fullScreen)
        XCTAssertEqual(placement(-0.01, -0.01, 1.02, 1.02), .fullScreen)
        XCTAssertEqual(placement(0, 0, 1.001, 1.001), .fullScreen)
        XCTAssertEqual(placement(0.5, 0, 0.51, 1.05), .rightHalf)
        XCTAssertEqual(placement(-0.2, 0, 0.7, 1), .leftHalf)
    }

    func testDegenerateRectsAreCustom() {
        XCTAssertEqual(placement(0, 0, 0, 0), .custom)
        XCTAssertEqual(placement(0, 0, 0, 1), .custom)
        XCTAssertEqual(placement(0, 0, 1, 0), .custom)
        XCTAssertEqual(placement(0, 0, -1, -1), .custom)
        XCTAssertEqual(placement(0.5, 0.5, 0.01, 0.01), .custom)
        // Entirely off the display.
        XCTAssertEqual(placement(1.2, 0, 0.5, 1), .custom)
        XCTAssertEqual(placement(0, -2, 1, 1), .custom)
        XCTAssertEqual(placement(.nan, 0, 1, 1), .custom)
        XCTAssertEqual(placement(0, 0, .infinity, 1), .custom)
    }
}
