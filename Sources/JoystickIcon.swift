import AppKit

/// Single-color status item. AppKit supplies the tint for each menu bar appearance.
func joystickIcon(enabled: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()

        let stem = NSBezierPath()
        stem.move(to: NSPoint(x: 6.25, y: 11))
        stem.line(to: NSPoint(x: 8.25, y: 5.5))
        stem.lineWidth = 2
        stem.stroke()
        NSBezierPath(roundedRect: NSRect(x: 11, y: 7, width: 4, height: 1.75),
                     xRadius: 0.8, yRadius: 0.8).fill()

        let ball = NSBezierPath(ovalIn: NSRect(x: 2.75, y: 11.25, width: 5, height: 5))
        let base = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 3.5),
                                xRadius: 1.25, yRadius: 1.25)
        for part in [ball, base] {
            part.lineWidth = 1.5
            part.stroke()
            if enabled { part.fill() }
        }
        return true
    }
    image.isTemplate = true
    return image
}
