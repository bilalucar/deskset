import XCTest
@testable import DesksetCore

final class KeyComboTests: XCTestCase {
    func testDisplayStringUsesMenuOrder() {
        let combo = KeyCombo(keyCode: 13, modifiers: KeyCombo.Modifier.all)
        XCTAssertEqual(combo.displayString(), "⌃⌥⇧⌘W")
        XCTAssertEqual(combo.displayString(keyName: "Ğ"), "⌃⌥⇧⌘Ğ")
    }

    func testValidity() {
        XCTAssertTrue(KeyCombo(keyCode: 13, modifiers: KeyCombo.Modifier.command).isValidGlobalShortcut)
        XCTAssertFalse(KeyCombo(keyCode: 13, modifiers: 0).isValidGlobalShortcut)
        XCTAssertFalse(KeyCombo(keyCode: 13, modifiers: KeyCombo.Modifier.shift).isValidGlobalShortcut)
        XCTAssertTrue(KeyCombo(keyCode: 122, modifiers: 0).isValidGlobalShortcut, "F1 alone is allowed")
        XCTAssertFalse(KeyCombo(keyCode: 55, modifiers: KeyCombo.Modifier.command).isValidGlobalShortcut)
        XCTAssertFalse(
            KeyCombo(keyCode: 12, modifiers: KeyCombo.Modifier.option).isValidGlobalShortcut,
            "⌥Q types @ on Turkish Q; Option alone must not be global"
        )
        XCTAssertTrue(KeyCombo(keyCode: 12, modifiers: KeyCombo.Modifier.control).isValidGlobalShortcut)
    }

    func testDecodingMasksUnknownModifierBits() throws {
        let json = #"{"keyCode":0,"modifiers":257}"#
        let combo = try JSONDecoder().decode(KeyCombo.self, from: Data(json.utf8))
        XCTAssertEqual(combo.modifiers, KeyCombo.Modifier.command)
    }

    func testStripsUnknownModifierBits() {
        let combo = KeyCombo(keyCode: 0, modifiers: KeyCombo.Modifier.command | 0x1)
        XCTAssertEqual(combo.modifiers, KeyCombo.Modifier.command)
    }
}
