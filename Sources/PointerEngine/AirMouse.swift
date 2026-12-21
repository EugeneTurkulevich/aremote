/// Moves the cursor by turning the remote while a finger rests on the touchpad. Pure logic, no system calls.
/// A finger that slides takes over: then PointerEngine moves the cursor as usual.
public struct AirMouse {
    public struct Vector: Equatable {
        public var x, y, z: Double
        public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    }

    public var speed = 1.0
    /// The finger rests and the remote's turning moves the cursor.
    public private(set) var isAiming = false

    static let restTime = 0.2, restRadius = 0.6   // s, mm: a finger this still has come to rest
    static let slideRadius = 2.5                  // mm; a thumb shifts a little while the hand turns
    static let drift = 0.5                        // s; how fast that slow shifting is forgiven
    static let clickDeadZone = 0.03               // rad; pressing the touchpad jerks the remote
    static let maxGap = 0.1                       // s; a longer pause starts anew
    static let still = 0.01                       // rad/s; below it the hand is not moving

    private var anchor: (x: Double, y: Double)?   // mm
    private var restingSince = 0.0, lastFrame = 0.0, lastMotion = -1.0
    private var smooth = (yaw: 0.0, pitch: 0.0)
    private var swallowed: (yaw: Double, pitch: Double)?

    public init() {}

    /// Forgets the finger, keeping the speed.
    public mutating func reset() {
        isAiming = false
        anchor = nil
        smooth = (0, 0)
        swallowed = nil
    }

    public mutating func clickChanged() { swallowed = (0, 0) }

    /// `contacts` holds only fingers that touch the surface.
    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        guard contacts.count == 1 else { reset(); return }
        let x = contacts[0].x * PointerEngine.width, y = contacts[0].y * PointerEngine.height
        defer { lastFrame = time }
        guard let a = anchor else { rest(x, y, time); return }
        let dx = x - a.x, dy = y - a.y, distance = (dx * dx + dy * dy).squareRoot()
        if isAiming, distance <= Self.slideRadius, time - lastMotion < Self.maxGap {
            let k = min(1, max(0, time - lastFrame) / Self.drift)
            anchor = (a.x + dx * k, a.y + dy * k)
        } else if isAiming || distance > Self.restRadius {
            isAiming = false
            rest(x, y, time)
        }
    }

    private mutating func rest(_ x: Double, _ y: Double, _ time: Double) {
        anchor = (x, y)
        restingSince = time
    }

    /// `attitude` is the vector part of the quaternion that turns the remote's axes into the room's (z up); `rate` is in
    /// rad/s about the remote's axes: x to its right, y to its nose, z up from the buttons.
    /// Returns screen points, y down.
    public mutating func motion(attitude q: Vector, rate: Vector, time: Double) -> (dx: Double, dy: Double)? {
        let dt = time - lastMotion
        lastMotion = time
        guard anchor != nil else { return nil }
        if !isAiming, time - restingSince >= Self.restTime {
            isAiming = true
            smooth = (0, 0)
        }
        guard isAiming, dt > 0, dt < Self.maxGap else { return nil }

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
        let w = max(0, 1 - q.x * q.x - q.y * q.y - q.z * q.z).squareRoot()
        func cross(_ a: Vector, _ b: Vector) -> Vector { Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
        let t = cross(q, v), u = cross(q, t)
        return Vector(v.x + 2 * (w * t.x + u.x), v.y + 2 * (w * t.y + u.y), v.z + 2 * (w * t.z + u.z))
    }
}
