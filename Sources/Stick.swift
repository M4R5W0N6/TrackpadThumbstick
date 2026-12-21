import Foundation

enum OutputMode: String, CaseIterable {
    case controller, arrows

    var label: String { self == .controller ? "Controller" : "Arrow Keys" }

    init(preference: String?) {
        self = preference.flatMap(Self.init(rawValue:)) ?? .controller
    }
}

enum Arrow: UInt16, CaseIterable {
    case left = 123, right, down, up
}

/// Trackpad coordinates use 72 points per inch, with positive Y pointing up.
struct Stick {
    static let deadZone = 0.15 * 72
    static let radius = 1.5 * 72
    private static let diagonal = tan(Double.pi / 8)

    static func vector(_ offset: CGPoint) -> CGPoint {
        let distance = hypot(offset.x, offset.y)
        guard distance.isFinite, distance > deadZone else { return .zero }
        let amount = min(1, (distance - deadZone) / (radius - deadZone))
        return CGPoint(x: offset.x / distance * amount, y: offset.y / distance * amount)
    }

    static func arrows(_ offset: CGPoint) -> Set<Arrow> {
        let point = vector(offset)
        var result: Set<Arrow> = []
        if abs(point.x) > abs(point.y) * diagonal { result.insert(point.x > 0 ? .right : .left) }
        if abs(point.y) > abs(point.x) * diagonal { result.insert(point.y > 0 ? .up : .down) }
        return result
    }
}
