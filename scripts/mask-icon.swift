// Turns full-bleed square artwork into a macOS-style app icon PNG:
// a 1024×1024 transparent canvas with the artwork clipped to an 824×824
// rounded-rect (Apple icon grid) and a soft drop shadow.
//
// Usage: swift scripts/mask-icon.swift <artwork.(png|jpg)> Resources/AppIcon.png
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let art = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write("usage: mask-icon.swift <input> <output.png>\n".data(using: .utf8)!)
    exit(1)
}

let canvas: CGFloat = 1024
let side: CGFloat = 824
let radius: CGFloat = 185.4
let rect = NSRect(x: (canvas - side) / 2, y: (canvas - side) / 2 + 10, width: side, height: side)

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
rep.size = NSSize(width: canvas, height: canvas)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high

let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

// Drop shadow under the icon shape.
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 24
shadow.set()
NSColor.black.setFill()
path.fill()
NSGraphicsContext.restoreGraphicsState()

// Artwork clipped to the icon shape.
NSGraphicsContext.saveGraphicsState()
path.addClip()
art.draw(in: rect, from: .zero, operation: .copy, fraction: 1)
NSGraphicsContext.restoreGraphicsState()

// Subtle inner highlight stroke.
NSColor.white.withAlphaComponent(0.18).setStroke()
let stroke = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
stroke.lineWidth = 2
stroke.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[2]))
print("wrote \(args[2])")
