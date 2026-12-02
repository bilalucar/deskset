import XCTest
@testable import DesksetCore

final class AutomationURLTests: XCTestCase {
    func testListsEveryRoutedURLInOrder() {
        let urls = AutomationURL.allCases.map { $0.string(scheme: "deskset", layoutName: "Work") }
        XCTAssertEqual(urls, [
            "deskset://apply?name=Work",
            "deskset://apply-matching",
            "deskset://undo",
            "deskset://save"
        ])
    }

    func testApplyFallsBackToPlaceholderName() {
        XCTAssertEqual(AutomationURL.apply.string(scheme: "deskset", layoutName: nil), "deskset://apply?name=Focus")
        XCTAssertEqual(AutomationURL.apply.string(scheme: "deskset", layoutName: ""), "deskset://apply?name=Focus")
    }

    func testApplyEncodesNameSoItRoundTrips() {
        let name = "Deep Work & Mail = 1+1 #2 Çalışma"
        let string = AutomationURL.apply.string(scheme: "deskset", layoutName: name)
        let components = URLComponents(string: string)
        XCTAssertEqual(components?.queryItems?.count, 1)
        XCTAssertEqual(components?.queryItems?.first { $0.name == "name" }?.value, name)
        XCTAssertNil(components?.fragment)
    }
}
