import AppKit

final class Trackpad {
    var onMove: ((CGPoint) -> Void)?
    var onReset: (() -> Void)?
    var onFailure: ((String) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var origin: (identity: NSObjectProtocol, point: CGPoint)?
    private let pointer = PointerGuard()
    private static let gesture = UInt32(NSEvent.EventType.gesture.rawValue)

    func start() throws {
        guard tap == nil else { return }
        let mask = CGEventMask(1) << Self.gesture
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let pad = Unmanaged<Trackpad>.fromOpaque(context).takeUnretainedValue()
            pad.consume(type, event)
            return Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .listenOnly, eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let loopSource = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            throw NSError(domain: "Trackpad", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Use Open Permission Settings to check TrackpadThumbstick. If it is already allowed, quit and reopen it, then retry."
            ])
        }
        tap = port
        source = loopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        guard CGEvent.tapIsEnabled(tap: port) else {
            stop()
            throw NSError(domain: "Trackpad", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "macOS did not enable the trackpad filter. Check Permission Settings and reopen TrackpadThumbstick."
            ])
        }
        pointer.onFailure = onFailure
        do { try pointer.start() } catch {
            stop()
            throw error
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
        pointer.stop()
    }

    private func consume(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            reset()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
                if !CGEvent.tapIsEnabled(tap: tap) {
                    onFailure?("Could not resume trackpad input.")
                }
            }
        } else if type.rawValue == Self.gesture {
            readTouches(event)
        }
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
