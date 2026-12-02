import AppKit
import ApplicationServices

/// Accessibility helpers for reading and moving other applications' windows.
enum AXWindows {
    /// Whether the app owns a real document window anywhere — any desktop,
    /// minimized or not. Uses WindowServer rather than Accessibility, which
    /// some apps limit to the current desktop. Menu-bar strips and other
    /// slivers that Electron apps keep around are ignored.
    static func hasContentWindow(for app: NSRunningApplication) -> Bool {
        guard let rawWindows = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return true
        }

        return rawWindows.contains { info in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
                    == app.processIdentifier,
                  (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let width = (bounds["Width"] as? NSNumber)?.doubleValue,
                  let height = (bounds["Height"] as? NSNumber)?.doubleValue
            else {
                return false
            }
            return width >= 120 && height >= 80
        }
    }

    /// The window to arrange: the frontmost standard window, else the
    /// largest normal-sized window of any subrole (some Electron and
    /// utility apps report their only window as a dialog or floating
    /// window), else the app's main or focused window.
    static func firstStandardWindow(for app: NSRunningApplication) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var windows = allWindows(of: appElement)
        if windows.isEmpty {
            // Electron only builds its accessibility tree on request.
            AXUIElementSetAttributeValue(
                appElement,
                "AXManualAccessibility" as CFString,
                kCFBooleanTrue
            )
            windows = allWindows(of: appElement)
        }

        if let standard = windows.first(where: {
            let subrole = stringAttribute(kAXSubroleAttribute, of: $0)
            return subrole == nil || subrole == (kAXStandardWindowSubrole as String)
        }) {
            return standard
        }

        var largest: AXUIElement?
        var largestArea: CGFloat = 0
        for window in windows {
            let windowSize = size(of: window)
            let area = windowSize.width * windowSize.height
            if windowSize.width >= 120, windowSize.height >= 80, area > largestArea {
                largest = window
                largestArea = area
            }
        }
        if let largest {
            return largest
        }

        for attribute in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] {
            var raw: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, attribute as CFString, &raw) == .success,
               let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() {
                return unsafeBitCast(raw, to: AXUIElement.self)
            }
        }
        return nil
    }

    /// One line describing the app's accessibility windows, for logs.
    static func diagnostics(for app: NSRunningApplication) -> String {
        let windows = allWindows(of: AXUIElementCreateApplication(app.processIdentifier))
        guard !windows.isEmpty else { return "no AX windows" }
        return windows.map { window in
            let size = size(of: window)
            return "\(stringAttribute(kAXSubroleAttribute, of: window) ?? "-") \(Int(size.width))x\(Int(size.height))"
        }.joined(separator: ", ")
    }

    private static func allWindows(of appElement: AXUIElement) -> [AXUIElement] {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            appElement,
            kAXWindowsAttribute as CFString,
            &raw
        ) == .success else {
            return []
        }
        return raw as? [AXUIElement] ?? []
    }

    private static func stringAttribute(_ name: String, of element: AXUIElement) -> String? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &raw) == .success else {
            return nil
        }
        return raw as? String
    }

    private static func size(of element: AXUIElement) -> CGSize {
        var raw: CFTypeRef?
        var size = CGSize.zero
        guard AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(unsafeBitCast(raw, to: AXValue.self), .cgSize, &size)
        else {
            return .zero
        }
        return size
    }

    static func set(window: AXUIElement, frame: CGRect) {
        AXUIElementSetAttributeValue(
            window,
            kAXMinimizedAttribute as CFString,
            kCFBooleanFalse
        )

        var position = frame.origin
        var size = frame.size

        guard let positionValue = AXValueCreate(.cgPoint, &position),
              let sizeValue = AXValueCreate(.cgSize, &size)
        else {
            return
        }

        // Size, position, size: some apps clamp the size against the screen
        // they're currently on, so the second resize lands it correctly.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, positionValue)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
    }
}
