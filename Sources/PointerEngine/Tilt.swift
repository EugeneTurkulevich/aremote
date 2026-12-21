import Foundation

/// How far the remote has turned since some moment, from its attitude alone: nothing adds up over time, so nothing drifts.
public enum Tilt {
    public enum Axis { case roll, pitch }   // positive: clockwise as seen by whoever holds the remote; nose up

    /// Radians, -π...π. `q` and `start` are the vector parts of attitude quaternions, as in AirMouse.
    static func angle(_ q: AirMouse.Vector, from start: AirMouse.Vector, _ axis: Axis) -> Double {
        let w = q.w, w0 = start.w, c = AirMouse.Vector.cross(start, q)
        let real = w0 * w + start.x * q.x + start.y * q.y + start.z * q.z
        let part = axis == .roll ? w0 * q.y - w * start.y - c.y : w0 * q.x - w * start.x - c.x
        let a = 2 * atan2(part, real)
        return a > .pi ? a - 2 * .pi : a < -.pi ? a + 2 * .pi : a
    }
}

/// The remote as a knob, while a button is held: one step for every few degrees of roll.
public struct Dial {
    static let deadZone = 10.0 * .pi / 180, step = 6.0 * .pi / 180

    private var start: AirMouse.Vector?, offset = 0.0, done = 0.0
    /// Turned far enough to mean it. Turning back does not end it: only letting go does.
    public private(set) var isTurning = false

    public init() {}

    /// Steps since the last report, clockwise positive.
    public mutating func motion(attitude q: AirMouse.Vector) -> Int {
        guard let start else { self.start = q; return 0 }
        let angle = Tilt.angle(q, from: start, .roll)
        if !isTurning {
            guard abs(angle) > Self.deadZone else { return 0 }
            isTurning = true
            offset = angle > 0 ? Self.deadZone : -Self.deadZone
        }
        let steps = ((angle - offset) / Self.step - done).rounded(.towardZero)   // a whole step back before it turns round
        done += steps
        return Int(steps)
    }
}

/// Fingers rest on the touchpad and the remote is tilted: the further, the faster.
public struct TiltRate {
    private let axis: Tilt.Axis, deadZone: Double, full: Double, slow: Double, fast: Double
    private var rest: FingerRest, start: AirMouse.Vector?
    /// Tilted at least once since the fingers came to rest.
    public private(set) var isTilting = false
    public var isHeld: Bool { rest.isHeld }

    /// Angles in degrees; `slow` and `fast` are the rates at the first and at the last of them.
    public init(_ axis: Tilt.Axis, fingers: Int, deadZone: Double, full: Double, slow: Double, fast: Double) {
        (self.axis, self.deadZone, self.full) = (axis, deadZone * .pi / 180, full * .pi / 180)
        (self.slow, self.fast) = (slow, fast)
        rest = FingerRest(fingers: fingers)
    }

    /// Also after a click: the tilt is then measured anew from how the remote is held.
    public mutating func reset() {
        rest.reset()
        start = nil
        isTilting = false
    }

    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        rest.frame(contacts, time: time)
        if !rest.isHeld { start = nil; isTilting = false }
    }

    /// What has built up since the last report: rate times time, with the sign of the angle.
    public mutating func motion(attitude q: AirMouse.Vector, time: Double) -> Double? {
        guard let dt = rest.motion(time: time) else { return nil }
        guard let start else { self.start = q; return nil }
        let angle = Tilt.angle(q, from: start, axis)
        guard abs(angle) > deadZone else { return nil }
        isTilting = true
        let t = min(1, (abs(angle) - deadZone) / (full - deadZone))
        let rate = slow + (fast - slow) * t * t
        return (angle > 0 ? rate : -rate) * dt
    }
}
