import XCTest
@testable import DesksetCore

final class OnboardingTests: XCTestCase {
    func testSkipsSatisfiedSteps() {
        var flow = OnboardingFlow()
        flow.advance(isTrusted: true, unmetRequirements: [], hasLayouts: false)
        XCTAssertEqual(flow.step, .firstLayout)
        flow.advance(isTrusted: true, unmetRequirements: [], hasLayouts: true)
        XCTAssertEqual(flow.step, .done)
    }

    func testShowsAllStepsForFreshMac() {
        var flow = OnboardingFlow()
        var seen: [OnboardingStep] = [flow.step]
        while flow.step != .done {
            flow.advance(isTrusted: false, unmetRequirements: [.fixedSpaceOrder], hasLayouts: false)
            seen.append(flow.step)
        }
        XCTAssertEqual(seen, OnboardingStep.allCases)
    }

    func testBackSkipsSatisfiedSteps() {
        var flow = OnboardingFlow()
        flow.advance(isTrusted: true, unmetRequirements: [], hasLayouts: false)
        XCTAssertEqual(flow.step, .firstLayout)
        flow.goBack(isTrusted: true, unmetRequirements: [], hasLayouts: false)
        XCTAssertEqual(flow.step, .welcome)
    }

    func testRequirementDefaults() {
        XCTAssertEqual(SystemRequirementCheck.unmet(spansDisplays: nil, mruSpaces: nil), [.fixedSpaceOrder])
        XCTAssertEqual(SystemRequirementCheck.unmet(spansDisplays: false, mruSpaces: false), [])
        XCTAssertEqual(
            SystemRequirementCheck.unmet(spansDisplays: true, mruSpaces: true),
            [.separateSpacesPerDisplay, .fixedSpaceOrder]
        )
    }
}
