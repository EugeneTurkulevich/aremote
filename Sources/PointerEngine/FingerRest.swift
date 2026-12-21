/// Notices fingers that lie still on the touchpad while the remote itself moves. Pure logic, no system calls.
struct FingerRest {
    static let restTime = 0.2, restRadius = 0.6   // s, mm: a finger this still has come to rest
    static let drift = 0.5                        // s; how fast that slow shifting is forgiven
    static let maxGap = 0.1                       // s; a longer pause starts anew

    let fingers: Int, slideRadius: Double         // mm; a thumb shifts a little while the hand turns
    /// The fingers rest and the sensors report: from now on the remote's movement counts, until a finger slides or leaves.
    private(set) var isHeld = false
    var isTouched: Bool { anchor != nil }

    private var anchor: (x: Double, y: Double)?   // mm, the middle of the fingers
    private var restingSince = 0.0, lastFrame = 0.0, lastMotion = -1.0

    init(fingers: Int, slideRadius: Double = 2.5) { self.fingers = fingers; self.slideRadius = slideRadius }

    mutating func reset() { isHeld = false; anchor = nil }

    mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        guard contacts.count == fingers else { reset(); return }
        let n = Double(fingers)
        let x = contacts.reduce(0) { $0 + $1.x } / n * PointerEngine.width, y = contacts.reduce(0) { $0 + $1.y } / n * PointerEngine.height
        defer { lastFrame = time }
        guard let a = anchor else { rest(x, y, time); return }
        let dx = x - a.x, dy = y - a.y, distance = (dx * dx + dy * dy).squareRoot()
        if isHeld, distance <= slideRadius, time - lastMotion < Self.maxGap {
            let k = min(1, max(0, time - lastFrame) / Self.drift)
            anchor = (a.x + dx * k, a.y + dy * k)
        } else if isHeld || distance > Self.restRadius {
            isHeld = false
            rest(x, y, time)
        }
    }

    private mutating func rest(_ x: Double, _ y: Double, _ time: Double) {
        anchor = (x, y)
        restingSince = time
    }

    /// For each report of the sensors: the time since the last one, s, while the fingers are held.
    mutating func motion(time: Double) -> Double? {
        let dt = time - lastMotion
        lastMotion = time
        guard isTouched else { return nil }
        if !isHeld, time - restingSince >= Self.restTime { isHeld = true }
        return isHeld && dt > 0 && dt < Self.maxGap ? dt : nil
    }
}
