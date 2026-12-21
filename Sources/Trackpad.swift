import AppKit

/// Track cursor position independently of contact lifetime. macOS can deliver
/// touch-generated mouse motion before the first or after the last touch frame.
struct PointerAnchor {
    private(set) var position: CGPoint

    mutating func correction(subtype: Int64, location: CGPoint) -> CGPoint? {
        if subtype == 3 { return position } // NSEvent.EventSubtype.touch
        position = location
        return nil
    }
}

final class Trackpad {
    var onMove: ((CGPoint) -> Void)?
    var onReset: (() -> Void)?
    var onFailure: ((String) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var origin: (identity: NSObjectProtocol, point: CGPoint)?
    private var pointer = PointerAnchor(position: .zero)
    private static let gesture = UInt32(NSEvent.EventType.gesture.rawValue)

    func start() throws {
        guard tap == nil else { return }
        let motion: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = motion.reduce(CGEventMask(1) << Self.gesture) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let pad = Unmanaged<Trackpad>.fromOpaque(context).takeUnretainedValue()
            return pad.consume(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let loopSource = CFMachPortCreateRunLoopSource(nil, port, 0),
              let currentPosition = CGEvent(source: nil)?.location else {
            throw NSError(domain: "Trackpad", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Use Open Permission Settings to check TrackpadThumbstick. If it is already allowed, quit and reopen it, then retry."
            ])
        }
        tap = port
        source = loopSource
        pointer = PointerAnchor(position: currentPosition)
        CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        guard CGEvent.tapIsEnabled(tap: port) else {
            stop()
            throw NSError(domain: "Trackpad", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "macOS did not enable the trackpad filter. Check Permission Settings and reopen TrackpadThumbstick."
            ])
        }
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        tap = nil
        reset()
    }

    private func consume(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            reset()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) {
                    onFailure?("Could not resume trackpad input.")
                }
            }
            return false
        }
        if type.rawValue == Self.gesture {
            readTouches(event)
            return false
        }

        let subtype = event.getIntegerValueField(.mouseEventSubtype)
        guard let anchor = pointer.correction(subtype: subtype, location: event.location) else {
            return false // Keep LinearMouse's location and deltas untouched.
        }
        // The event location can still be the pre-motion position. Always
        // restore the actual cursor, even if the event appears not to have moved.
        let combined = CGEventSource.forThumbstick()
        let result = withExtendedLifetime(combined) { CGWarpMouseCursorPosition(anchor) }
        if result != .success { onFailure?("macOS could not restore the pointer position.") }
        return true
    }

    private func readTouches(_ event: CGEvent) {
        guard let frame = NSEvent(cgEvent: event) else { reset(); return }
        let touches = frame.allTouches()
        guard touches.count == 1, let touch = touches.first, touch.type == .indirect,
              !touch.phase.intersection(.touching).isEmpty else {
            reset()
            return
        }
        let p = touch.normalizedPosition
        guard let origin, origin.identity.isEqual(touch.identity), touch.phase != .began else {
            reset()
            self.origin = (touch.identity, p)
            onMove?(.zero)
            return
        }
        onMove?(CGPoint(x: (p.x - origin.point.x) * touch.deviceSize.width,
                        y: (p.y - origin.point.y) * touch.deviceSize.height))
    }

    private func reset() {
        guard origin != nil else { return }
        origin = nil
        onReset?()
    }

    deinit { stop() }
}
