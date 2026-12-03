import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let directory = output.deletingPathExtension().appendingPathExtension("iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
        let p = CGFloat(pixels)
        NSColor.systemBlue.setFill()
        NSBezierPath(roundedRect: NSRect(x: p * 0.04, y: p * 0.04, width: p * 0.92, height: p * 0.92), xRadius: p * 0.20, yRadius: p * 0.20).fill()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: p * 0.20, y: p * 0.31, width: p * 0.60, height: p * 0.44), xRadius: p * 0.08, yRadius: p * 0.08).fill()
        let tail = NSBezierPath(); tail.move(to: NSPoint(x: p * 0.29, y: p * 0.36)); tail.line(to: NSPoint(x: p * 0.29, y: p * 0.20)); tail.line(to: NSPoint(x: p * 0.45, y: p * 0.35)); tail.close(); tail.fill()
        NSColor.systemBlue.setFill()
        for (y, width) in [(0.59, 0.40), (0.45, 0.29)] {
            NSBezierPath(roundedRect: NSRect(x: p * 0.30, y: p * y, width: p * width, height: p * 0.04), xRadius: p * 0.02, yRadius: p * 0.02).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", "-o", output.path, directory.path]
try process.run(); process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(1) }
try FileManager.default.removeItem(at: directory)
