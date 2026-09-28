import AppKit
import Foundation

// Usage:
//   make-icon <destination-directory>              -> writes the .iconset PNGs
//   make-icon <destination-directory> --catalog    -> also writes AppIcon Contents.json
//
// The same generator feeds both the icns used by build-app.sh and the
// AppIcon.appiconset asset catalog used by the DMG target.
let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    FileHandle.standardError.write(Data("make-icon: missing destination directory\n".utf8))
    exit(2)
}
let destination = URL(fileURLWithPath: arguments[1])
let writeCatalog = arguments.contains("--catalog")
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

private func roundedDisplayFont(size: CGFloat) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: .heavy)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded),
          let rounded = NSFont(descriptor: descriptor, size: size) else {
        return base
    }
    return rounded
}

func iconPNG(pixelSize: Int) throws -> Data {
    let side = CGFloat(pixelSize)
    // Render into an explicitly sized bitmap so each file has exactly the
    // pixel dimensions the asset catalog expects (no Retina upscaling).
    guard let representation = NSBitmapImageRep(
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
    ), let context = NSGraphicsContext(bitmapImageRep: representation) else {
        throw NSError(domain: "JarvisIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create icon bitmap"])
    }
    representation.size = NSSize(width: side, height: side)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    defer {
        NSGraphicsContext.restoreGraphicsState()
    }

    let rect = NSRect(x: 0, y: 0, width: side, height: side)
    NSColor.clear.setFill()
    rect.fill()

    let center = NSPoint(x: side / 2, y: side / 2)
    let detailed = pixelSize >= 32

    // 1. Rounded squircle tile with a deep-ocean gradient.
    let inset = side * 0.075
    let tile = NSRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
    let tilePath = NSBezierPath(
        roundedRect: tile,
        xRadius: side * 0.225,
        yRadius: side * 0.225
    )
    NSGradient(colors: [
        NSColor(calibratedRed: 0.03, green: 0.10, blue: 0.22, alpha: 1),
        NSColor(calibratedRed: 0.01, green: 0.32, blue: 0.46, alpha: 1),
        NSColor(calibratedRed: 0.02, green: 0.05, blue: 0.14, alpha: 1)
    ])?.draw(in: tilePath, angle: -38)

    // 2. Soft centre glow behind the mark.
    if detailed {
        if let glow = NSGradient(colors: [
            NSColor(calibratedRed: 0.35, green: 0.95, blue: 1, alpha: 0.34),
            NSColor(calibratedRed: 0.10, green: 0.55, blue: 0.85, alpha: 0.10),
            NSColor.clear
        ]) {
            glow.draw(in: NSBezierPath(ovalIn: tile.insetBy(dx: -tile.width * 0.05, dy: -tile.height * 0.05)), relativeCenterPosition: .zero)
        }
    }

    // 3. Subtle orbit ring with a small companion dot.
    if detailed {
        NSGraphicsContext.current?.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: center.x, yBy: center.y)
        transform.rotate(byDegrees: -24)
        transform.translateX(by: -center.x, yBy: -center.y)
        transform.concat()

        let orbitRadius = side * 0.325
        let orbitRect = NSRect(
            x: center.x - orbitRadius,
            y: center.y - orbitRadius * 0.74,
            width: orbitRadius * 2,
            height: orbitRadius * 1.48
        )
        NSColor(calibratedRed: 0.42, green: 0.94, blue: 1, alpha: 0.42).setStroke()
        let orbit = NSBezierPath(ovalIn: orbitRect)
        orbit.lineWidth = max(1, side * 0.013)
        orbit.stroke()

        let dotRadius = side * 0.028
        let dotCenter = NSPoint(x: orbitRect.maxX, y: orbitRect.midY)
        let dot = NSBezierPath(ovalIn: NSRect(
            x: dotCenter.x - dotRadius,
            y: dotCenter.y - dotRadius,
            width: dotRadius * 2,
            height: dotRadius * 2
        ))
        NSColor(calibratedRed: 0.78, green: 0.99, blue: 1, alpha: 0.95).setFill()
        dot.fill()
        NSGraphicsContext.current?.restoreGraphicsState()
    }

    // 4. Bold rounded "J" with a cyan glow.
    let fontSize = side * (detailed ? 0.56 : 0.62)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let text = NSAttributedString(string: "J", attributes: [
        .font: roundedDisplayFont(size: fontSize),
        .foregroundColor: NSColor.white,
        .paragraphStyle: paragraph
    ])
    let textSize = text.size()
    let textOrigin = NSPoint(
        x: center.x - textSize.width / 2,
        y: center.y - textSize.height / 2
    )

    if detailed {
        NSGraphicsContext.current?.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = NSColor(calibratedRed: 0.32, green: 0.92, blue: 1, alpha: 0.90)
        glow.shadowBlurRadius = side * 0.085
        glow.shadowOffset = .zero
        glow.set()
        text.draw(at: textOrigin)
        NSGraphicsContext.current?.restoreGraphicsState()
    }
    text.draw(at: textOrigin)

    context.flushGraphics()
    guard let data = representation.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "JarvisIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode icon PNG"])
    }
    return data
}

for output in outputs {
    try iconPNG(pixelSize: output.pixels).write(to: destination.appendingPathComponent(output.name))
}

if writeCatalog {
    let images: [[String: String]] = [
        ["filename": "icon_16x16.png", "idiom": "mac", "scale": "1x", "size": "16x16"],
        ["filename": "icon_16x16@2x.png", "idiom": "mac", "scale": "2x", "size": "16x16"],
        ["filename": "icon_32x32.png", "idiom": "mac", "scale": "1x", "size": "32x32"],
        ["filename": "icon_32x32@2x.png", "idiom": "mac", "scale": "2x", "size": "32x32"],
        ["filename": "icon_128x128.png", "idiom": "mac", "scale": "1x", "size": "128x128"],
        ["filename": "icon_128x128@2x.png", "idiom": "mac", "scale": "2x", "size": "128x128"],
        ["filename": "icon_256x256.png", "idiom": "mac", "scale": "1x", "size": "256x256"],
        ["filename": "icon_256x256@2x.png", "idiom": "mac", "scale": "2x", "size": "256x256"],
        ["filename": "icon_512x512.png", "idiom": "mac", "scale": "1x", "size": "512x512"],
        ["filename": "icon_512x512@2x.png", "idiom": "mac", "scale": "2x", "size": "512x512"]
    ]
    let catalog: [String: Any] = [
        "images": images,
        "info": ["author": "xcode", "version": 1]
    ]
    let data = try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: destination.appendingPathComponent("Contents.json"))
}
