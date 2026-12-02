import Foundation

/// A global keyboard shortcut expressed with Carbon virtual key codes and
/// Carbon modifier masks, so it can be registered with `RegisterEventHotKey`
/// without any conversion. Kept free of AppKit/Carbon imports for testability.
public struct KeyCombo: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    public let modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Modifier.all
    }

    private enum CodingKeys: String, CodingKey { case keyCode, modifiers }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            keyCode: try container.decode(UInt32.self, forKey: .keyCode),
            modifiers: try container.decode(UInt32.self, forKey: .modifiers)
        )
    }

    public enum Modifier {
        // Values match Carbon's cmdKey, shiftKey, optionKey and controlKey.
        public static let command: UInt32 = 1 << 8
        public static let shift: UInt32 = 1 << 9
        public static let option: UInt32 = 1 << 11
        public static let control: UInt32 = 1 << 12
        public static let all: UInt32 = command | shift | option | control
    }

    public var hasCommand: Bool { modifiers & Modifier.command != 0 }
    public var hasShift: Bool { modifiers & Modifier.shift != 0 }
    public var hasOption: Bool { modifiers & Modifier.option != 0 }
    public var hasControl: Bool { modifiers & Modifier.control != 0 }

    /// A combo is usable as a global shortcut when it can't collide with
    /// typing: it needs Command or Control (Option alone types characters
    /// such as @ on many layouts), or must be a function key.
    public var isValidGlobalShortcut: Bool {
        if KeyNames.functionKeys[keyCode] != nil {
            return true
        }
        guard !KeyNames.modifierKeyCodes.contains(keyCode) else {
            return false
        }
        return hasCommand || hasControl
    }

    /// Modifier symbols in the order macOS menus use: ⌃⌥⇧⌘.
    public var modifierSymbols: String {
        var result = ""
        if hasControl { result += "⌃" }
        if hasOption { result += "⌥" }
        if hasShift { result += "⇧" }
        if hasCommand { result += "⌘" }
        return result
    }

    /// Human readable form, e.g. "⌃⌥⌘W". `keyName` lets the app substitute a
    /// keyboard-layout-aware name; otherwise a US layout name is used.
    public func displayString(keyName: String? = nil) -> String {
        modifierSymbols + (keyName ?? KeyNames.name(for: keyCode))
    }
}

public enum KeyNames {
    static let modifierKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    static let functionKeys: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18",
        80: "F19", 90: "F20"
    ]

    static let specialKeys: [UInt32: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑", 76: "⌤"
    ]

    static let ansiKeys: [UInt32: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H",
        34: "I", 38: "J", 40: "K", 37: "L", 46: "M", 45: "N", 31: "O",
        35: "P", 12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V",
        13: "W", 7: "X", 16: "Y", 6: "Z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6",
        26: "7", 28: "8", 25: "9",
        27: "-", 24: "=", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'",
        43: ",", 47: ".", 44: "/", 50: "`",
        82: "Num0", 83: "Num1", 84: "Num2", 85: "Num3", 86: "Num4",
        87: "Num5", 88: "Num6", 89: "Num7", 91: "Num8", 92: "Num9"
    ]

    /// True for keys whose label depends on the active keyboard layout.
    public static func isLayoutDependent(_ keyCode: UInt32) -> Bool {
        ansiKeys[keyCode] != nil && !(82...92).contains(keyCode)
    }

    public static func name(for keyCode: UInt32) -> String {
        functionKeys[keyCode]
            ?? specialKeys[keyCode]
            ?? ansiKeys[keyCode]
            ?? "#\(keyCode)"
    }
}
