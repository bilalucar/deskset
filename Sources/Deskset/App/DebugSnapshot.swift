#if DEBUG
import AppKit

enum DebugSnapshot {
    @MainActor
    static func writeVisibleWindows(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, window) in NSApp.windows.enumerated() where window.isVisible {
            guard let view = window.contentView?.superview ?? window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = window.title.isEmpty ? "window-\(index)" : window.title
            let safe = name.replacingOccurrences(of: "/", with: "-")
            try? rep.representation(using: .png, properties: [:])?
                .write(to: directory.appendingPathComponent("\(safe).png"))
        }
    }
}
#endif
