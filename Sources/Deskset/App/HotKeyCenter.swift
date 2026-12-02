import AppKit
import Carbon
import DesksetCore
import OSLog

/// Registers system-wide shortcuts through Carbon's hot key API, which works
/// without Input Monitoring permission.
final class HotKeyCenter {
    private var registrations: [UInt32: (ref: EventHotKeyRef, owner: UUID)] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextIdentifier: UInt32 = 1
    private let onPress: (UUID) -> Void
    private let logger = Logger(subsystem: AppInfo.bundleIdentifier, category: "hotkeys")
    private static let signature = OSType(0x4453_4B53) // "DSKS"

    init(onPress: @escaping (UUID) -> Void) {
        self.onPress = onPress
        installHandler()
    }

    deinit {
        unregisterAll()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    /// Replaces all registrations. Returns the owners whose shortcut could
    /// not be registered, usually because another app already uses it.
    @discardableResult
    func register(_ bindings: [(owner: UUID, combo: KeyCombo)]) -> Set<UUID> {
        unregisterAll()
        var failures = Set<UUID>()

        for binding in bindings {
            let identifier = nextIdentifier
            nextIdentifier &+= 1
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                binding.combo.keyCode,
                binding.combo.modifiers,
                EventHotKeyID(signature: Self.signature, id: identifier),
                GetApplicationEventTarget(),
                0,
                &reference
            )

            if status == noErr, let reference {
                registrations[identifier] = (reference, binding.owner)
            } else {
                logger.error("Could not register \(binding.combo.displayString(), privacy: .public): \(status)")
                failures.insert(binding.owner)
            }
        }

        return failures
    }

    func unregisterAll() {
        for registration in registrations.values {
            UnregisterEventHotKey(registration.ref)
        }
        registrations.removeAll()
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }

                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.signature == HotKeyCenter.signature else {
                    return OSStatus(eventNotHandledErr)
                }

                let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                if let owner = center.registrations[hotKeyID.id]?.owner {
                    DispatchQueue.main.async {
                        center.onPress(owner)
                    }
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }
}

/// Converts between AppKit events and Carbon hot key values, and names keys
/// using the user's current keyboard layout (so "Z" shows as "Y" on QWERTZ).
enum KeyboardLayout {
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= KeyCombo.Modifier.command }
        if flags.contains(.shift) { result |= KeyCombo.Modifier.shift }
        if flags.contains(.option) { result |= KeyCombo.Modifier.option }
        if flags.contains(.control) { result |= KeyCombo.Modifier.control }
        return result
    }

    static func displayString(for combo: KeyCombo) -> String {
        combo.displayString(keyName: localizedKeyName(for: combo.keyCode))
    }

    static func localizedKeyName(for keyCode: UInt32) -> String? {
        guard KeyNames.isLayoutDependent(keyCode),
              let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let rawLayout = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else {
            return nil
        }

        let layoutData = Unmanaged<CFData>.fromOpaque(rawLayout).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)

        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let pointer = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return OSStatus(paramErr)
            }
            return UCKeyTranslate(
                pointer,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                characters.count,
                &length,
                &characters
            )
        }

        guard status == noErr, length > 0 else {
            return nil
        }

        let name = String(utf16CodeUnits: characters, count: length)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name.uppercased()
    }
}
