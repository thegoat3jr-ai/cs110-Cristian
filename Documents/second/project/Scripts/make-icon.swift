import AppKit
import Foundation

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

let outputs: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func iconPNG(pixelSize: Int) throws -> Data {
    let image = NSImage(size: NSSize(width: pixelSize, height: pixelSize))
    image.lockFocusFlipped(false)
    defer { image.unlockFocus() }

    let rect = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
    NSColor.clear.setFill()
    rect.fill()

    let inset = CGFloat(pixelSize) * 0.055
    let tile = NSRect(x: inset, y: inset, width: CGFloat(pixelSize) - inset * 2, height: CGFloat(pixelSize) - inset * 2)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: CGFloat(pixelSize) * 0.23, yRadius: CGFloat(pixelSize) * 0.23)
    NSGradient(colors: [
        NSColor(calibratedRed: 0.01, green: 0.08, blue: 0.20, alpha: 1),
        NSColor(calibratedRed: 0.01, green: 0.34, blue: 0.48, alpha: 1),
        NSColor(calibratedRed: 0.03, green: 0.05, blue: 0.16, alpha: 1)
    ])!.draw(in: tilePath, angle: -35)

    let center = NSPoint(x: CGFloat(pixelSize) / 2, y: CGFloat(pixelSize) / 2)
    let outerRadius = CGFloat(pixelSize) * 0.29
    let ringRect = NSRect(x: center.x - outerRadius, y: center.y - outerRadius, width: outerRadius * 2, height: outerRadius * 2)
    NSColor(calibratedRed: 0.35, green: 0.92, blue: 1, alpha: 0.34).setStroke()
    let ring = NSBezierPath(ovalIn: ringRect)
    ring.lineWidth = max(1, CGFloat(pixelSize) * 0.018)
    ring.stroke()

    let innerRadius = CGFloat(pixelSize) * 0.20
    let innerRect = NSRect(x: center.x - innerRadius, y: center.y - innerRadius, width: innerRadius * 2, height: innerRadius * 2)
    NSGradient(colors: [
        NSColor(calibratedRed: 0.86, green: 1, blue: 1, alpha: 1),
        NSColor(calibratedRed: 0.05, green: 0.72, blue: 0.95, alpha: 1),
        NSColor(calibratedRed: 0.03, green: 0.18, blue: 0.44, alpha: 1)
    ])!.draw(in: NSBezierPath(ovalIn: innerRect), angle: 90)

    let starSize = CGFloat(pixelSize) * 0.105
    let star = NSBezierPath()
    for index in 0..<8 {
        let angle = CGFloat(index) * .pi / 4 - .pi / 2
        let radius = index.isMultiple(of: 2) ? starSize : starSize * 0.30
        let point = NSPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        if index == 0 { star.move(to: point) } else { star.line(to: point) }
    }
    star.close()
    NSColor.white.setFill()
    star.fill()

    guard let representation = NSBitmapImageRep(focusedViewRect: rect),
          let data = representation.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "JarvisIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode icon PNG"])
    }
    return data
}

for output in outputs {
    try iconPNG(pixelSize: output.pixels).write(to: destination.appendingPathComponent(output.name))
}
