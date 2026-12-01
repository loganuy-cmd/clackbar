import AppKit
import Foundation

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func renderIcon(pointSize: Int, scale: Int) -> Data? {
    let pixelSize = pointSize * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pointSize, height: pointSize)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pointSize)
    let inset = s * 0.08
    let outerRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let outerPath = NSBezierPath(roundedRect: outerRect, xRadius: s * 0.22, yRadius: s * 0.22)

    // Deep charcoal keycap base
    let baseGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.21, alpha: 1.0),
        NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.13, alpha: 1.0)
    ])!
    baseGrad.draw(in: outerPath, angle: -90)

    // Top keycap dish
    let dishInset = s * 0.17
    let dishRect = NSRect(x: dishInset, y: dishInset + s * 0.03, width: s - dishInset * 2, height: s - dishInset * 2)
    let dishPath = NSBezierPath(roundedRect: dishRect, xRadius: s * 0.14, yRadius: s * 0.14)
    let dishGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.24, green: 0.26, blue: 0.32, alpha: 1.0),
        NSColor(calibratedRed: 0.18, green: 0.19, blue: 0.24, alpha: 1.0)
    ])!
    dishGrad.draw(in: dishPath, angle: 90)

    NSColor(calibratedWhite: 1.0, alpha: 0.12).setStroke()
    dishPath.lineWidth = max(1.0, s * 0.012)
    dishPath.stroke()

    // Mechanical MX cross stem housing in warm amber-gold
    let stemBoxSize = s * 0.30
    let stemBoxRect = NSRect(
        x: (s - stemBoxSize) / 2,
        y: (s - stemBoxSize) / 2 + s * 0.03,
        width: stemBoxSize,
        height: stemBoxSize
    )
    let stemBoxPath = NSBezierPath(roundedRect: stemBoxRect, xRadius: s * 0.06, yRadius: s * 0.06)
    NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.07, alpha: 1.0).setStroke()
    stemBoxPath.lineWidth = max(1.5, s * 0.028)
    stemBoxPath.stroke()

    // MX '+' stem cross
    let crossLen = s * 0.17
    let crossThick = s * 0.048
    let cx = stemBoxRect.midX
    let cy = stemBoxRect.midY
    NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.18, alpha: 1.0).setFill()
    NSBezierPath(roundedRect: NSRect(x: cx - crossLen / 2, y: cy - crossThick / 2, width: crossLen, height: crossThick), xRadius: crossThick * 0.3, yRadius: crossThick * 0.3).fill()
    NSBezierPath(roundedRect: NSRect(x: cx - crossThick / 2, y: cy - crossLen / 2, width: crossThick, height: crossLen), xRadius: crossThick * 0.3, yRadius: crossThick * 0.3).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let sizes: [(name: String, pt: Int, scale: Int)] = [
    ("icon_16x16.png", 16, 1),
    ("icon_16x16@2x.png", 16, 2),
    ("icon_32x32.png", 32, 1),
    ("icon_32x32@2x.png", 32, 2),
    ("icon_128x128.png", 128, 1),
    ("icon_128x128@2x.png", 128, 2),
    ("icon_256x256.png", 256, 1),
    ("icon_256x256@2x.png", 256, 2),
    ("icon_512x512.png", 512, 1),
    ("icon_512x512@2x.png", 512, 2)
]

for item in sizes {
    if let png = renderIcon(pointSize: item.pt, scale: item.scale) {
        try png.write(to: outputDir.appendingPathComponent(item.name))
    }
}
