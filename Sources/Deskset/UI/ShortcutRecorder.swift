import AppKit
import DesksetCore
import SwiftUI

/// A click-to-record control for a global shortcut. Escape cancels,
/// Delete/Backspace clears the current shortcut.
struct ShortcutRecorder: View {
    let shortcut: KeyCombo?
    let onChange: (KeyCombo?) -> String?

    @EnvironmentObject private var model: AppModel
    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: toggleRecording) {
                    HStack(spacing: 6) {
                        Image(systemName: isRecording ? "record.circle" : "keyboard")
                            .foregroundStyle(isRecording ? Color.red : Color.secondary)
                        Text(label)
                            .font(.system(.body, design: .rounded).weight(shortcut == nil ? .regular : .semibold))
                            .foregroundStyle(shortcut == nil && !isRecording ? .secondary : .primary)
                    }
                    .frame(minWidth: 150, alignment: .leading)
                }
                .help(L("shortcut.recordHelp"))

                if shortcut != nil && !isRecording {
                    Button {
                        message = onChange(nil)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L("shortcut.clear"))
                }
            }

            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear(perform: stopRecording)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            stopRecording()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecording()
        }
    }

    private var label: String {
        if isRecording {
            return L("shortcut.recording")
        }
        guard let shortcut else {
            return L("shortcut.none")
        }
        return KeyboardLayout.displayString(for: shortcut)
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        message = nil
        isRecording = true
        model.setHotKeysSuspended(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event)
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        if isRecording {
            isRecording = false
            model.setHotKeysSuspended(false)
        }
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modifiers = KeyboardLayout.carbonModifiers(from: flags)
        let keyCode = UInt32(event.keyCode)

        if modifiers == 0 && keyCode == 53 { // Escape
            stopRecording()
            return
        }
        if modifiers == 0 && (keyCode == 51 || keyCode == 117) { // Delete
            stopRecording()
            message = onChange(nil)
            return
        }

        let combo = KeyCombo(keyCode: keyCode, modifiers: modifiers)
        guard combo.isValidGlobalShortcut else {
            message = L("shortcut.invalid")
            NSSound.beep()
            return
        }

        stopRecording()
        message = onChange(combo)
    }
}
