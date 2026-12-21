/// Moves the cursor by turning the remote while a finger rests on the touchpad. Pure logic, no system calls.
/// A finger that slides takes over: then PointerEngine moves the cursor as usual.
public struct AirMouse {
    public struct Vector: Equatable {
        public var x, y, z: Double
        public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }

        /// The rest of a unit quaternion.
        var w: Double { max(0, 1 - x * x - y * y - z * z).squareRoot() }
        static func cross(_ a: Vector, _ b: Vector) -> Vector { Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
    }

    public var speed = 1.0
    /// The finger rests and the remote's turning moves the cursor.
    public var isAiming: Bool { rest.isHeld }

    static let clickDeadZone = 0.03               // rad; pressing the touchpad jerks the remote
    static let still = 0.01                       // rad/s; below it the hand is not moving

    private var rest = FingerRest(fingers: 1)
    private var smooth = (yaw: 0.0, pitch: 0.0)
    private var swallowed: (yaw: Double, pitch: Double)?

    public init() {}

    /// Forgets the finger, keeping the speed.
    public mutating func reset() {
        rest.reset()
        smooth = (0, 0)
        swallowed = nil
    }

    public mutating func clickChanged() { swallowed = (0, 0) }

    /// `contacts` holds only fingers that touch the surface.
    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        if contacts.count == 1 { rest.frame(contacts, time: time) } else { reset() }
    }

    /// `attitude` is the vector part of the quaternion that turns the remote's axes into the room's (z up); `rate` is in
    /// rad/s about the remote's axes: x to its right, y to its nose, z up from the buttons.
    /// Returns screen points, y down.
    public mutating func motion(attitude q: Vector, rate: Vector, time: Double) -> (dx: Double, dy: Double)? {
        let wasAiming = isAiming, dt = rest.motion(time: time)
        if !wasAiming { smooth = (0, 0) }
        guard let dt else { return nil }

        let turn = Self.turn(q, rate), size = (turn.yaw * turn.yaw + turn.pitch * turn.pitch).squareRoot()
        // Slow turns are smoothed against a trembling hand, fast ones go through without delay.
        let k = min(1, 0.3 + 1.4 * size)
        smooth.yaw += (turn.yaw - smooth.yaw) * k
        smooth.pitch += (turn.pitch - smooth.pitch) * k
        let velocity = (smooth.yaw * smooth.yaw + smooth.pitch * smooth.pitch).squareRoot()
        guard velocity > Self.still else { return nil }
        if var s = swallowed {
            s.yaw += smooth.yaw * dt
            s.pitch += smooth.pitch * dt
            swallowed = (s.yaw * s.yaw + s.pitch * s.pitch).squareRoot() > Self.clickDeadZone ? nil : s
            return nil
        }
        let gain = min(2800, 900 + 1400 * velocity) * speed   // points per rad: slow = precise, fast = far
        return (-smooth.yaw * dt * gain, -smooth.pitch * dt * gain)
    }

    /// Turning left and nose up, as seen in the room: a remote held at a slant still moves the cursor straight.
    static func turn(_ q: Vector, _ rate: Vector) -> (yaw: Double, pitch: Double) {
        let nose = rotate(q, Vector(0, 1, 0)), flat = (nose.x * nose.x + nose.y * nose.y).squareRoot()
        guard flat > 0.25 else { return (rate.z, rate.x) }   // it points up or down: there is no "left" in the room
        let world = rotate(q, rate)
        return (world.z, (world.x * nose.y - world.y * nose.x) / flat)
    }

    static func rotate(_ q: Vector, _ v: Vector) -> Vector {
        let w = q.w, t = Vector.cross(q, v), u = Vector.cross(q, t)
        return Vector(v.x + 2 * (w * t.x + u.x), v.y + 2 * (w * t.y + u.y), v.z + 2 * (w * t.z + u.z))
    }
}
