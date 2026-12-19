// Run from the repository root with swift scripts/generate-icon.swift.
import AppKit

let catalog = URL(fileURLWithPath: "Assets.xcassets", isDirectory: true)
let folder = catalog.appendingPathComponent("AppIcon.appiconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func render(_ size: Int) -> Data {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    let context = NSGraphicsContext.current!.cgContext
    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 185, yRadius: 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 22 * scale,
                      color: NSColor.black.withAlphaComponent(0.24).cgColor)
    NSColor.white.setFill()
    tile.fill()
    context.restoreGState()
    let top = NSColor(srgbRed: 1, green: 0.98, blue: 0.95, alpha: 1)
    let bottom = NSColor(srgbRed: 0.94, green: 0.91, blue: 0.88, alpha: 1)
    NSGradient(starting: top, ending: bottom)!.draw(in: tile, angle: -90)

    // Widen the gap a little at notification sizes so the dot stays separate.
    let gap: CGFloat = size <= 32 ? 22 : 17
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 272,
                  startAngle: 48 + gap, endAngle: 408 - gap)
    arc.lineWidth = 106
    NSColor.black.setStroke()
    arc.stroke()
    NSColor(srgbRed: 1, green: 0.33, blue: 0, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 638, y: 658, width: 112, height: 112)).fill()
    return image.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = "icon_\(points)x\(points)" + (factor == 2 ? "@2x" : "") + ".png"
        images.append(["filename": name, "idiom": "mac", "scale": "\(factor)x", "size": "\(points)x\(points)"])
        try render(points * factor).write(to: folder.appendingPathComponent(name))
    }
}

let info: [String: Any] = ["author": "xcode", "version": 1]
for directory in [catalog, folder] {
    var contents: [String: Any] = ["info": info]
    if directory == folder { contents["images"] = images }
    let data = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: directory.appendingPathComponent("Contents.json"))
}
