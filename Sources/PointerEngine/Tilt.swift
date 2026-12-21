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

/// The remote as two knobs, while a button is held: one step for every few degrees of roll, or of the nose going up.
/// A hand never turns about one axis only, so whichever gets past its dead zone first is the one until the button is let go.
public struct Dial {
    static let rollDeadZone = 10.0 * .pi / 180, pitchDeadZone = 12.0 * .pi / 180
    static let rollStep = 6.0 * .pi / 180, pitchStep = 4.0 * .pi / 180   // a wrist tilts less far than it rolls

    private var start: AirMouse.Vector?, offset = 0.0, done = 0.0
    /// Set once it has turned far enough to mean it. Turning back does not end it: only letting go does.
    public private(set) var axis: Tilt.Axis?

    public init() {}

    /// Steps about `axis` since the last report, clockwise and nose up positive.
    public mutating func motion(attitude q: AirMouse.Vector) -> Int {
        guard let start else { self.start = q; return 0 }
        if axis == nil {
            let roll = Tilt.angle(q, from: start, .roll) / Self.rollDeadZone, pitch = Tilt.angle(q, from: start, .pitch) / Self.pitchDeadZone
            guard max(abs(roll), abs(pitch)) > 1 else { return 0 }
            let isRoll = abs(roll) >= abs(pitch)
            axis = isRoll ? .roll : .pitch
            offset = isRoll ? (roll > 0 ? Self.rollDeadZone : -Self.rollDeadZone) : (pitch > 0 ? Self.pitchDeadZone : -Self.pitchDeadZone)
        }
        guard let axis else { return 0 }
        let angle = Tilt.angle(q, from: start, axis)
        let steps = ((angle - offset) / (axis == .roll ? Self.rollStep : Self.pitchStep) - done).rounded(.towardZero)   // a whole step back before it turns round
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

/// Two resting fingers and a tilt scroll the page: the nose up or down, or the remote rolled to a side.
/// One direction at a time, so that a page read downwards does not slide sideways; level again, the other one is free.
public struct TiltScroll {
    private var vertical = TiltRate(.pitch, fingers: 2, deadZone: 8, full: 40, slow: 60, fast: 3000)     // points per second
    private var horizontal = TiltRate(.roll, fingers: 2, deadZone: 12, full: 45, slow: 60, fast: 3000)
    private var axis: Tilt.Axis?

    /// Tilted at least once since the fingers came to rest.
    public var isTilting: Bool { vertical.isTilting || horizontal.isTilting }

    public init() {}

    public mutating func reset() {
        vertical.reset()
        horizontal.reset()
        axis = nil
    }

    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        vertical.frame(contacts, time: time)
        horizontal.frame(contacts, time: time)
        if !vertical.isHeld { axis = nil }
    }

    /// How far the content moves, in points, y down: nose down shows what is below, a roll to the right what is on the right.
    public mutating func motion(attitude q: AirMouse.Vector, time: Double) -> (dx: Double, dy: Double)? {
        let v = vertical.motion(attitude: q, time: time), h = horizontal.motion(attitude: q, time: time)
        if (axis == .pitch && v == nil) || (axis == .roll && h == nil) { axis = nil }
        if axis == nil { axis = v != nil ? .pitch : h != nil ? .roll : nil }
        switch axis {
        case .pitch: return v.map { (0, $0) }
        case .roll: return h.map { (-$0, 0) }
        case nil: return nil
        }
    }
}
