import XCTest
@testable import DesksetCore

final class DisplayChangeAutoApplyTests: XCTestCase {
    private let laptop = ConnectedDisplay(identifier: "LAPTOP", isBuiltIn: true, isMain: true)
    private let left = ConnectedDisplay(identifier: "LEFT", isBuiltIn: false, isMain: false)
    private let right = ConnectedDisplay(identifier: "RIGHT", isBuiltIn: false, isMain: false)
    private let coding = UUID()
    private let meeting = UUID()
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    /// Docking: laptop alone → laptop + external, settled, a layout fits.
    private func docking(
        _ edit: (inout DisplayChangeAutoApply.Input) -> Void = { _ in }
    ) -> DisplayChangeAutoApply.Decision {
        var input = DisplayChangeAutoApply.Input(
            isEnabled: true,
            previousDisplays: [laptop],
            currentDisplays: [laptop, left],
            matchingLayoutID: coding,
            lastAutoApply: nil,
            lastDisplayChange: start,
            now: start.addingTimeInterval(DisplayChangeAutoApply.settleDelay),
            isApplying: false,
            isTrusted: true
        )
        edit(&input)
        return DisplayChangeAutoApply.decide(input)
    }

    // MARK: - Basic rules

    func testChangedDisplaysWithMatchApply() {
        XCTAssertEqual(docking(), .apply(layoutID: coding))
    }

    func testUndockingAppliesTooLayoutForLaptopAlone() {
        let decision = docking {
            $0.previousDisplays = [self.laptop, self.left]
            $0.currentDisplays = [self.laptop]
            $0.matchingLayoutID = self.meeting
        }
        XCTAssertEqual(decision, .apply(layoutID: meeting))
    }

    func testDisabledByDefaultSettingNeverApplies() {
        XCTAssertEqual(docking { $0.isEnabled = false }, .skip(.disabled))
    }

    func testSameDisplaySetDoesNotApply() {
        let decision = docking { $0.previousDisplays = [self.laptop, self.left] }
        XCTAssertEqual(decision, .skip(.displaysUnchanged))
    }

    func testNoMatchingLayoutDoesNotApply() {
        XCTAssertEqual(docking { $0.matchingLayoutID = nil }, .skip(.noMatchingLayout))
    }

    func testWhileApplyingDoesNotApply() {
        XCTAssertEqual(docking { $0.isApplying = true }, .skip(.applying))
    }

    func testWithoutAccessibilityDoesNotApply() {
        XCTAssertEqual(docking { $0.isTrusted = false }, .skip(.untrusted))
    }

    func testInitialLaunchWithoutPreviousDisplaysDoesNotApply() {
        XCTAssertEqual(docking { $0.previousDisplays = nil }, .skip(.noPreviousDisplays))
    }

    func testNoConnectedDisplaysDoesNotApply() {
        let decision = docking {
            $0.currentDisplays = []
            $0.matchingLayoutID = nil
        }
        XCTAssertEqual(decision, .skip(.noDisplays))
    }

    // MARK: - Settling

    func testWaitsUntilDisplaysSettle() {
        let decision = docking { $0.now = self.start.addingTimeInterval(0.5) }
        XCTAssertEqual(decision, .skip(.notSettled(remaining: 1.5)))
    }

    func testAppliesExactlyWhenSettleDelayHasPassed() {
        let decision = docking {
            $0.now = self.start.addingTimeInterval(DisplayChangeAutoApply.settleDelay)
        }
        XCTAssertEqual(decision, .apply(layoutID: coding))
    }

    func testDisabledWinsOverNotSettled() {
        let decision = docking {
            $0.isEnabled = false
            $0.now = self.start
        }
        XCTAssertEqual(decision, .skip(.disabled))
    }

    // MARK: - Cooldown

    func testCooldownBlocksSameLayoutForSameDisplays() {
        let decision = docking {
            $0.lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature([self.laptop, self.left]),
                layoutID: self.coding,
                date: self.start.addingTimeInterval(-30)
            )
        }
        XCTAssertEqual(decision, .skip(.cooldown))
    }

    func testCooldownAllowsAgainAfterItExpires() {
        let decision = docking {
            $0.lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature([self.laptop, self.left]),
                layoutID: self.coding,
                date: $0.now.addingTimeInterval(-DisplayChangeAutoApply.cooldown)
            )
        }
        XCTAssertEqual(decision, .apply(layoutID: coding))
    }

    func testCooldownAllowsDifferentDisplays() {
        let decision = docking {
            $0.lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature([self.laptop]),
                layoutID: self.coding,
                date: $0.now.addingTimeInterval(-5)
            )
        }
        XCTAssertEqual(decision, .apply(layoutID: coding))
    }

    func testCooldownAllowsDifferentLayoutForSameDisplays() {
        let decision = docking {
            $0.lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature([self.laptop, self.left]),
                layoutID: self.meeting,
                date: $0.now.addingTimeInterval(-5)
            )
        }
        XCTAssertEqual(decision, .apply(layoutID: coding))
    }

    func testCooldownSignatureIgnoresDisplayOrder() {
        let decision = docking {
            $0.lastAutoApply = AutoApplyRecord(
                signature: DisplaySignature([self.left, self.laptop]),
                layoutID: self.coding,
                date: $0.now.addingTimeInterval(-5)
            )
        }
        XCTAssertEqual(decision, .skip(.cooldown))
    }

    // MARK: - Comparing display sets

    func testReorderedDisplaysAreNotAChange() {
        // Moving a monitor in the Displays arrangement reorders left-to-right.
        let decision = docking {
            $0.previousDisplays = [self.left, self.laptop]
            $0.currentDisplays = [self.laptop, self.left]
        }
        XCTAssertEqual(decision, .skip(.displaysUnchanged))
    }

    func testMainDisplayChangeIsNotAChange() {
        let mainLeft = ConnectedDisplay(identifier: "LEFT", isBuiltIn: false, isMain: true)
        let secondaryLaptop = ConnectedDisplay(identifier: "LAPTOP", isBuiltIn: true, isMain: false)
        let decision = docking {
            $0.previousDisplays = [self.laptop, self.left]
            $0.currentDisplays = [secondaryLaptop, mainLeft]
        }
        XCTAssertEqual(decision, .skip(.displaysUnchanged))
    }

    func testSwappingOneMonitorForAnotherIsAChange() {
        let decision = docking {
            $0.previousDisplays = [self.laptop, self.left]
            $0.currentDisplays = [self.laptop, self.right]
        }
        XCTAssertEqual(decision, .apply(layoutID: coding))
    }

    func testDuplicateIdentifiersAreCounted() {
        // Mirroring can briefly report the same display twice.
        XCTAssertNotEqual(DisplaySignature([laptop, laptop]), DisplaySignature([laptop]))
    }

    func testSignatureIsOrderIndependent() {
        XCTAssertEqual(
            DisplaySignature([left, laptop, right]),
            DisplaySignature([right, left, laptop])
        )
    }

    // MARK: - Baseline

    func testBaselineIsKeptWhileWaitingOrBusy() {
        XCTAssertFalse(DisplayChangeAutoApply.Decision.skip(.notSettled(remaining: 1)).acceptsCurrentDisplays)
        XCTAssertFalse(DisplayChangeAutoApply.Decision.skip(.applying).acceptsCurrentDisplays)
        XCTAssertFalse(DisplayChangeAutoApply.Decision.skip(.noDisplays).acceptsCurrentDisplays)
    }

    func testBaselineMovesOnOtherwise() {
        XCTAssertTrue(DisplayChangeAutoApply.Decision.apply(layoutID: coding).acceptsCurrentDisplays)
        XCTAssertTrue(DisplayChangeAutoApply.Decision.skip(.noMatchingLayout).acceptsCurrentDisplays)
        XCTAssertTrue(DisplayChangeAutoApply.Decision.skip(.displaysUnchanged).acceptsCurrentDisplays)
        XCTAssertTrue(DisplayChangeAutoApply.Decision.skip(.disabled).acceptsCurrentDisplays)
    }
}
