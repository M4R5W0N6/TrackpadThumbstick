import AppKit

/// One key down and one key up per direction. Timers generate only repeats,
/// including while the trackpad is stationary and no movement events arrive.
final class Keyboard {
    enum Action { case down, repeated, up }
    private var held: [Arrow: Timer] = [:]
    private let emit: (Arrow, Action) -> Void
    private let delay: TimeInterval
    private let interval: TimeInterval

    init(delay: TimeInterval = NSEvent.keyRepeatDelay,
         interval: TimeInterval = NSEvent.keyRepeatInterval,
         emit: @escaping (Arrow, Action) -> Void = Keyboard.post) {
        self.delay = delay
        self.interval = max(0.015, interval)
        self.emit = emit
    }

    func set(_ keys: Set<Arrow>) {
        for key in held.keys.filter({ !keys.contains($0) }) {
            held.removeValue(forKey: key)?.invalidate()
            emit(key, .up)
        }
        for key in keys where held[key] == nil {
            emit(key, .down)
            let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                self?.emit(key, .repeated)
            }
            timer.fireDate = Date(timeIntervalSinceNow: delay)
            held[key] = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private static func post(_ arrow: Arrow, _ action: Action) {
        guard let source = CGEventSource.forThumbstick() else { return }
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: arrow.rawValue,
                                  keyDown: action != .up) else { return }
        event.flags = []
        event.setIntegerValueField(.keyboardEventAutorepeat, value: action == .repeated ? 1 : 0)
        event.post(tap: .cgSessionEventTap)
    }

    deinit { set([]) }
}

extension CGEventSource {
    /// Permit physical input immediately after synthetic keys and pointer correction.
    static func forThumbstick() -> CGEventSource? {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return nil }
        let permit: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents,
                                         .permitSystemDefinedEvents]
        source.localEventsSuppressionInterval = 0
        source.setLocalEventsFilterDuringSuppressionState(permit, state: .eventSuppressionStateSuppressionInterval)
        source.setLocalEventsFilterDuringSuppressionState(permit, state: .eventSuppressionStateRemoteMouseDrag)
        return source
    }
}
