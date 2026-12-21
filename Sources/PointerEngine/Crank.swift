import Foundation

/// The hand draws circles in the air with the remote, like turning a crank, while a finger rests on the touchpad.
/// On a circle the direction of movement itself goes round, and that is what is counted: the size does not matter.
public struct Crank {
    static let still = 0.35                    // rad/s; slower than this there is no reliable direction
    static let wild = 7.0                      // rad/s; faster is shaking, not drawing
    static let engage = 1.5 * Double.pi        // so far round one way before it counts: a wave or a jerk never gets there
    static let step = 0.5 * Double.pi          // then four steps a turn
    static let jump = 1.0                      // rad between two reports; more is a movement back, not round
    static let pause = 0.3                     // s without movement ends it

    private var rest = FingerRest(fingers: 1, slideRadius: 4)   // the thumb shifts more on circles
    private var smooth = (x: 0.0, y: 0.0), phase: Double?, travel = 0.0, idle = 0.0
    /// Circles are being drawn.
    public private(set) var isTurning = false
    public var isHeld: Bool { rest.isHeld }

    public init() {}

    public mutating func reset() {
        rest.reset()
        stop()
        smooth = (0, 0)
    }

    private mutating func stop() { (phase, travel, idle, isTurning) = (nil, 0, 0, false) }

    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        rest.frame(contacts, time: time)
        if !rest.isHeld { stop() }
    }

    /// Steps since the last report, clockwise positive as seen by whoever holds the remote.
    public mutating func motion(attitude q: AirMouse.Vector, rate: AirMouse.Vector, time: Double) -> Int {
        guard let dt = rest.motion(time: time) else { return 0 }
        let turn = AirMouse.turn(q, rate)
        smooth.x += (-turn.yaw - smooth.x) * 0.4     // to the right
        smooth.y += (turn.pitch - smooth.y) * 0.4    // up
        let speed = (smooth.x * smooth.x + smooth.y * smooth.y).squareRoot()
        guard speed < Self.wild else { stop(); return 0 }
        guard speed > Self.still else {
            idle += dt
            if idle > Self.pause { stop() }
            return 0
        }
        idle = 0
        let now = atan2(smooth.y, smooth.x)
        defer { phase = now }
        guard let phase else { return 0 }
        var change = phase - now   // clockwise the angle falls
        if change > .pi { change -= 2 * .pi } else if change < -.pi { change += 2 * .pi }
        guard abs(change) < Self.jump else { travel = 0; return 0 }
        if !isTurning {
            if travel * change < 0 { travel = 0 }   // the other way: start over
            travel += change
            guard abs(travel) >= Self.engage else { return 0 }
            isTurning = true
            travel = 0
            return change > 0 ? 1 : -1
        }
        travel += change
        let steps = (travel / Self.step).rounded(.towardZero)
        travel -= steps * Self.step
        return Int(steps)
    }
}
