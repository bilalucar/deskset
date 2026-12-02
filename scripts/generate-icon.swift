#!/usr/bin/env swift
// Renders the app icon at every size macOS needs and builds AppIcon.icns.
// Usage: swift scripts/generate-icon.swift Resources/AppIcon.icns
import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon.icns"
let iconset = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func render(pixels: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    let s = CGFloat(pixels) / 1024
    cg.scaleBy(x: s, y: s)

    // Squircle body following Apple's icon grid (824pt body on a 1024 canvas).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 24
    shadow.set()
    color(0x1E2A5A).setFill()
    bodyPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    NSGradient(colors: [color(0x2B3A8C), color(0x4A5BE0), color(0x37B4C8)],
               atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
        .draw(in: body, angle: -60)
    // Soft top highlight.
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)])!
        .draw(in: CGRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Three windows arranged like a layout: one tall, two stacked.
    func window(_ rect: CGRect, accent: NSColor, bars: Int) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 34, yRadius: 34)
        NSGraphicsContext.saveGraphicsState()
        let windowShadow = NSShadow()
        windowShadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
        windowShadow.shadowOffset = NSSize(width: 0, height: -14)
        windowShadow.shadowBlurRadius = 30
        windowShadow.set()
        NSColor.white.withAlphaComponent(0.96).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let titleBar = CGRect(x: rect.minX, y: rect.maxY - 64, width: rect.width, height: 64)
        accent.setFill()
        NSBezierPath(rect: titleBar).fill()
        for index in 0..<3 {
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: CGRect(x: rect.minX + 30 + CGFloat(index) * 34, y: titleBar.midY - 11, width: 22, height: 22)).fill()
        }
        // Content lines.
        for index in 0..<bars {
            let y = titleBar.minY - 50 - CGFloat(index) * 46
            guard y > rect.minY + 24 else { break }
            let width = (rect.width - 72) * (index % 3 == 2 ? 0.55 : (index % 2 == 0 ? 0.9 : 0.75))
            color(0x1E2A5A, 0.13).setFill()
            NSBezierPath(roundedRect: CGRect(x: rect.minX + 36, y: y, width: width, height: 20), xRadius: 10, yRadius: 10).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    window(CGRect(x: 196, y: 236, width: 300, height: 552), accent: color(0x4A5BE0), bars: 8)
    window(CGRect(x: 528, y: 528, width: 300, height: 260), accent: color(0x37B4C8), bars: 3)
    window(CGRect(x: 528, y: 236, width: 300, height: 260), accent: color(0xF2A541), bars: 3)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let sizes: [(String, Int)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024)
]
for (name, pixels) in sizes {
    let data = render(pixels: pixels).representation(using: .png, properties: [:])!
    try data.write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
// Also keep a 1024px PNG for README/website use.
let previewURL = URL(fileURLWithPath: output).deletingPathExtension().appendingPathExtension("png")
try render(pixels: 1024).representation(using: .png, properties: [:])!.write(to: previewURL)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output]
try process.run()
process.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(process.terminationStatus == 0 ? "Wrote \(output)" : "iconutil failed")
exit(process.terminationStatus)
