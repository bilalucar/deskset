import AppKit
import SwiftUI

/// Caches application icons by bundle identifier for list and preview views.
@MainActor
enum AppIconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleIdentifier: String) -> NSImage {
        if let cached = cache[bundleIdentifier] {
            return cached
        }
        let image: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            image = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage()
        }
        cache[bundleIdentifier] = image
        return image
    }
}

struct AppIcon: View {
    let bundleIdentifier: String
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: AppIconCache.icon(for: bundleIdentifier))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}
