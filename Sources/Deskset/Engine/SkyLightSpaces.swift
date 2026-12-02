import CoreGraphics
import Darwin
import Foundation

/// Thin wrapper over private SkyLight/CoreDock symbols resolved at runtime.
/// Every entry point degrades to a no-op when a symbol is missing, so a
/// future macOS release can't crash the app.
final class SkyLightSpaces {
    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopySpacesForWindows = @convention(c) (
        Int32,
        Int32,
        CFArray
    ) -> Unmanaged<CFArray>?
    private typealias ProcessAssignToSpace = @convention(c) (Int32, pid_t, UInt64) -> CGError
    private typealias DockNotification = @convention(c) (CFString, Int32) -> CGError

    private let skyLightHandle: UnsafeMutableRawPointer?
    private let hiServicesHandle: UnsafeMutableRawPointer?
    private let mainConnectionID: MainConnectionID?
    private let copyManagedDisplaySpaces: CopyManagedDisplaySpaces?
    private let copySpacesForWindows: CopySpacesForWindows?
    private let processAssignToSpace: ProcessAssignToSpace?
    private let dockNotification: DockNotification?

    init() {
        skyLightHandle = dlopen(
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            RTLD_LAZY
        )
        hiServicesHandle = dlopen(
            "/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices",
            RTLD_LAZY
        )
        mainConnectionID = Self.load("SLSMainConnectionID", from: skyLightHandle)
        copyManagedDisplaySpaces = Self.load(
            "SLSCopyManagedDisplaySpaces",
            from: skyLightHandle
        )
        copySpacesForWindows = Self.load(
            "SLSCopySpacesForWindows",
            from: skyLightHandle
        )
        processAssignToSpace = Self.load(
            "SLSProcessAssignToSpace",
            from: skyLightHandle
        ) ?? Self.load("CGSProcessAssignToSpace", from: skyLightHandle)
        dockNotification = Self.load(
            "CoreDockSendNotification",
            from: hiServicesHandle
        )
    }

    /// Whether the symbols needed for desktop management are present.
    var isAvailable: Bool {
        mainConnectionID != nil
            && copyManagedDisplaySpaces != nil
            && copySpacesForWindows != nil
            && processAssignToSpace != nil
    }

    deinit {
        if let skyLightHandle {
            dlclose(skyLightHandle)
        }
        if let hiServicesHandle {
            dlclose(hiServicesHandle)
        }
    }

    /// Regular desktops of `screen`, in Mission Control order. Empty means
    /// the display couldn't be found; every real display has at least one.
    func userSpaces(on screen: ScreenDescriptor) -> [UInt64] {
        guard let rawSpaces = displayEntry(for: screen)?["Spaces"] as? [[String: Any]] else {
            return []
        }

        return rawSpaces.compactMap { space in
            let type = (space["type"] as? NSNumber)?.intValue
            let identifier = (space["ManagedSpaceID"] as? NSNumber)?.uint64Value
            return type == 0 ? identifier : nil
        }
    }

    func currentSpace(on screen: ScreenDescriptor) -> UInt64? {
        guard let current = displayEntry(for: screen)?["Current Space"] as? [String: Any] else {
            return nil
        }

        return (current["ManagedSpaceID"] as? NSNumber)?.uint64Value
    }

    /// Finds the WindowServer entry for a display by UUID, then by the
    /// legacy "Main" key, then — when Spaces span all displays and there is
    /// only one entry — that shared entry.
    private func displayEntry(for screen: ScreenDescriptor) -> [String: Any]? {
        guard let mainConnectionID,
              let copyManagedDisplaySpaces,
              let rawDisplays = copyManagedDisplaySpaces(mainConnectionID())?.takeRetainedValue(),
              let displays = rawDisplays as? [[String: Any]]
        else {
            return nil
        }

        for key in screen.spacesKeys {
            if let match = displays.first(where: {
                ($0["Display Identifier"] as? String)?.caseInsensitiveCompare(key) == .orderedSame
            }) {
                return match
            }
        }

        return displays.count == 1 ? displays[0] : nil
    }

    func assign(processIdentifier: pid_t, to spaceIdentifier: UInt64) -> Bool {
        guard let mainConnectionID, let processAssignToSpace else {
            return false
        }

        return processAssignToSpace(
            mainConnectionID(),
            processIdentifier,
            spaceIdentifier
        ) == .success
    }

    func process(_ processIdentifier: pid_t, isOn spaceIdentifier: UInt64) -> Bool {
        guard let mainConnectionID,
              let copySpacesForWindows,
              let rawWindows = CGWindowListCopyWindowInfo(
                  .optionAll,
                  kCGNullWindowID
              ) as? [[String: Any]]
        else {
            return false
        }

        let windowIdentifiers = rawWindows.compactMap { info -> NSNumber? in
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? NSNumber,
                  ownerPID.int32Value == processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? NSNumber,
                  layer.intValue == 0,
                  let windowIdentifier = info[kCGWindowNumber as String] as? NSNumber
            else {
                return nil
            }

            return windowIdentifier
        }

        guard !windowIdentifiers.isEmpty,
              let rawSpaces = copySpacesForWindows(
                  mainConnectionID(),
                  0x7,
                  windowIdentifiers as CFArray
              )?.takeRetainedValue(),
              let identifiers = rawSpaces as? [NSNumber]
        else {
            return false
        }

        return identifiers.contains { $0.uint64Value == spaceIdentifier }
    }

    func spaceIdentifiers(for windowIdentifier: CGWindowID) -> [UInt64] {
        guard let mainConnectionID,
              let copySpacesForWindows,
              let rawSpaces = copySpacesForWindows(
                  mainConnectionID(),
                  0x7,
                  [NSNumber(value: windowIdentifier)] as CFArray
              )?.takeRetainedValue(),
              let identifiers = rawSpaces as? [NSNumber]
        else {
            return []
        }

        return identifiers.map(\.uint64Value)
    }

    func processDiagnostics(_ processIdentifier: pid_t) -> String {
        guard let rawWindows = CGWindowListCopyWindowInfo(
            .optionAll,
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return "CGWindow list unavailable"
        }

        let windows = rawWindows.filter { info in
            (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
                == processIdentifier
        }
        let descriptions = windows.map { info in
            let identifier = info[kCGWindowNumber as String] as? NSNumber
            let layer = info[kCGWindowLayer as String] as? NSNumber
            return "\(identifier?.intValue ?? -1):L\(layer?.intValue ?? -1)"
        }

        return descriptions.isEmpty
            ? "no WindowServer windows for PID"
            : "windows \(descriptions.joined(separator: ","))"
    }

    func toggleMissionControl() -> Bool {
        dockNotification?("com.apple.expose.awake" as CFString, 0) == .success
    }

    private static func load<T>(
        _ symbol: String,
        from handle: UnsafeMutableRawPointer?
    ) -> T? {
        guard let handle, let pointer = dlsym(handle, symbol) else {
            return nil
        }

        return unsafeBitCast(pointer, to: T.self)
    }
}
