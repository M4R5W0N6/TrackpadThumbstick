// Run from the repository root with: swift Scripts/Icon.swift
import AppKit

typealias Path = NSBezierPath

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
    Path(ovalIn: NSRect(x: x, y: y, width: w, height: h))
}

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
    Path(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

extension Path {
    func shade(_ stops: [Int], _ angle: CGFloat = -90) {
        NSGradient(colors: stops.map(color))!.draw(in: self, angle: angle)
    }

    func shadow(_ blur: CGFloat, _ drop: CGFloat, _ opacity: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let cg = NSGraphicsContext.current!.cgContext
        cg.setShadow(
            offset: CGSize(width: 0, height: -drop * cg.ctm.d), blur: blur * cg.ctm.d,
            color: NSColor.black.withAlphaComponent(opacity).cgColor)
        NSColor.black.setFill()
        fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

func artwork() {
    // The macOS tile occupies 824 of 1024 pixels, leaving the outer margin transparent.
    let tile = rect(100, 100, 824, 824, 185)
    tile.shadow(24, 10, 0.36)
    tile.shade([0x899dba, 0x324264, 0x101829])
    rect(105, 105, 814, 814, 181).shade([0x425777, 0x20334f, 0x101c34], -69)

    // Beveled console with a foreshortened deck.
    let body = rect(202, 235, 620, 202, 59)
    body.shadow(42, 21, 0.63)
    body.shade([0x8a97ac, 0xd7dfec, 0xb3c0d4, 0x818eaa], -88)
    let deck = Path()
    deck.move(to: NSPoint(x: 308, y: 489))
    deck.line(to: NSPoint(x: 716, y: 489))
    deck.curve(to: NSPoint(x: 774, y: 464), controlPoint1: NSPoint(x: 747, y: 489),
               controlPoint2: NSPoint(x: 761, y: 484))
    deck.line(to: NSPoint(x: 814, y: 402))
    deck.curve(to: NSPoint(x: 762, y: 331), controlPoint1: NSPoint(x: 838, y: 365),
               controlPoint2: NSPoint(x: 808, y: 331))
    deck.line(to: NSPoint(x: 262, y: 331))
    deck.curve(to: NSPoint(x: 210, y: 402), controlPoint1: NSPoint(x: 216, y: 331),
               controlPoint2: NSPoint(x: 186, y: 365))
    deck.line(to: NSPoint(x: 250, y: 464))
    deck.curve(to: NSPoint(x: 308, y: 489), controlPoint1: NSPoint(x: 263, y: 484),
               controlPoint2: NSPoint(x: 277, y: 489))
    deck.close()
    deck.shade([0xffffff, 0xd5deee, 0xffffff], -84)
    oval(598, 375, 129, 55).shadow(14, 6, 0.35)
    rect(600, 379, 125, 66, 32).shade([0x981735, 0xff422d, 0xad0e26], 0)
    oval(600, 398, 125, 55).shade([0xff4631, 0xff9878], -80)

    // Pivot, shaft and ball.
    oval(318, 363, 244, 93).shade([0x70819b, 0xffffff])
    oval(324, 368, 232, 82).shade([0x0c1422, 0x4a5b78])
    oval(347, 385, 186, 87).shade([0x7f91ad, 0x293852, 0x0d1626], -58)
    let shaft = rect(-41, -22, 82, 321, 41)
    var transform = AffineTransform()
    transform.translate(x: 440, y: 437)
    transform.rotate(byDegrees: 15)
    shaft.transform(using: transform)
    shaft.shadow(13, 6, 0.26)
    shaft.shade([0x75849d, 0xffffff, 0xbac9df, 0x667993, 0x36425a], 15)
    let ball = oval(228, 536, 296, 296)
    ball.shadow(32, 12, 0.36)
    NSGradient(colors: [0xffbaa1, 0xff5c42, 0xfc2b18, 0xb60624, 0x750e22].map(color))!
        .draw(in: ball, relativeCenterPosition: NSPoint(x: -0.35, y: 0.45))
    let gleam = oval(-47, -19, 94, 38)
    var highlight = AffineTransform()
    highlight.translate(x: 327, y: 770)
    highlight.rotate(byDegrees: 27)
    gleam.transform(using: highlight)
    gleam.shade([0xfffbef, 0xffb29e], -76)
}

let files = FileManager.default
let temp = files.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try files.createDirectory(at: temp, withIntermediateDirectories: false)
defer { try? files.removeItem(at: temp) }

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        artwork()
        NSGraphicsContext.current = nil
        let suffix = scale == 1 ? "" : "@2x"
        let url = temp.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }
}

try files.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", temp.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
if tool.terminationStatus != 0 { throw CocoaError(.fileWriteUnknown) }
