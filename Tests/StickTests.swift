import AppKit

@main
struct StickTests {
    static func main() {
        precondition(OutputMode(preference: nil) == .controller)
        precondition(OutputMode(preference: "arrows") == .arrows)
        precondition(OutputMode(preference: "unknown") == .controller)
        for p in [CGPoint.zero, CGPoint(x: Stick.deadZone, y: 0), CGPoint(x: 4, y: 5)] {
            precondition(Stick.vector(p) == .zero && Stick.arrows(p).isEmpty)
        }

        let half = (Stick.radius + Stick.deadZone) / 2
        let directions: [Set<Arrow>] = [
            [.right], [.up, .right], [.up], [.up, .left],
            [.left], [.down, .left], [.down], [.down, .right]
        ]
        for (i, arrows) in directions.enumerated() {
            let angle = Double(i) * .pi / 4
            for (distance, magnitude) in [(half, 0.5), (Stick.radius, 1.0), (300, 1.0)] {
                let p = CGPoint(x: distance * cos(angle), y: distance * sin(angle))
                let v = Stick.vector(p)
                precondition(abs(v.x - magnitude * cos(angle)) < 1e-8)
                precondition(abs(v.y - magnitude * sin(angle)) < 1e-8)
                precondition(Stick.arrows(p) == arrows)
            }
        }

        // Only change the trackpad driver. Keep other tools' custom curves on
        // both enable and cleanup. These fixtures never write to a real device.
        typealias Pointer = TrackpadPointer
        func record(_ type: String) -> Pointer.Record {
            ["ServiceFilterDebug": [["plugin": ["Class": "IOHIDPointerScrollFilter",
                                               "HIDPointerAccelerationType": type]]]]
        }
        precondition(Pointer.filter(record("HIDMouseAcceleration")) == nil)
        precondition(Pointer.filter(record("HIDTrackpadAcceleration")) != nil)
        let plain: Pointer.Record = ["Property": [:] as Pointer.Record]
        let ours: Pointer.Record = ["Property": [Pointer.key: Pointer.muted]]
        let custom: Pointer.Record = ["Property": [Pointer.key: [["HIDAccelGainLinear": 42]]]]
        precondition(Pointer.decision(for: plain, enabling: true) == .change)
        precondition(Pointer.decision(for: plain, enabling: false) == .skip)
        precondition(Pointer.decision(for: ours, enabling: false) == .change)
        precondition(Pointer.decision(for: custom, enabling: false) == .skip)
        precondition(Pointer.decision(for: custom, enabling: true) == .conflict)
        precondition(Pointer.decision(for: [:], enabling: true) == .conflict)

        for degrees in [22.4, 22.6, 67.4, 67.6] {
            let angle = degrees * .pi / 180
            let expected: Set<Arrow> = degrees < 22.5 ? [.right] : (degrees > 67.5 ? [.up] : [.right, .up])
            let offset = CGPoint(x: cos(angle) * half, y: sin(angle) * half)
            precondition(Stick.arrows(offset) == expected)
        }

        // An injected sink exercises the real timers without posting OS keys.
        var changes: [(Arrow, Keyboard.Action)] = []
        let keyboard = Keyboard(delay: 0.02, interval: 0.02) { changes.append(($0, $1)) }
        keyboard.set([.up, .left])
        keyboard.set([.up, .left])
        precondition(changes.count == 2)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.11))
        for key in [Arrow.up, .left] {
            precondition(changes.contains { $0 == key && $1 == .repeated })
        }
        keyboard.set([.up])
        precondition(changes.last?.0 == .left && changes.last?.1 == .up)
        keyboard.set([])
        precondition(changes.last?.0 == .up && changes.last?.1 == .up)
        let count = changes.count
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
        precondition(changes.count == count)
        print("Passed output preferences, dead zone, eight directions, analog range, trackpad selection and cleanup, repeat and release.")
    }
}
