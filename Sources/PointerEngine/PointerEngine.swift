/// Turns raw touch frames into cursor and scroll deltas. Pure logic, no system calls.
public struct PointerEngine {
    public struct Contact: Equatable {
        public let id: Int32, x: Double, y: Double   // normalized 0...1, origin bottom-left
        public init(id: Int32, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
    }

    public enum Output: Equatable {
        case move(dx: Double, dy: Double)     // screen points, y down
        case scroll(dx: Double, dy: Double)   // finger travel in points, y down
    }

    public var speed = 1.0

    // A1962 surface size, from ioreg "Sensor Surface Width/Height" (1/100 mm).
    static let width = 34.6, height = 36.4
    /// Travel ignored after touch-down or a click, so that pressing does not shift the cursor.
    static let deadZone = 0.6, clickDeadZone = 1.5   // mm
    static let scrollGain = 14.0                     // points per mm
    static let maxGap = 0.1                          // s; a longer pause starts a new gesture

    private var last: [Contact] = []
    private var lastTime = 0.0
    private var pending = (x: 0.0, y: 0.0)
    private var threshold = deadZone

    public init() {}

    /// Forgets the current gesture, keeping the speed.
    public mutating func reset() { last = []; pending = (0, 0) }

    public mutating func clickChanged() {
        pending = (0, 0)
        threshold = Self.clickDeadZone
    }

    /// `contacts` holds only fingers that touch the surface.
    public mutating func frame(_ contacts: [Contact], time: Double) -> Output? {
        let now = contacts.sorted { $0.id < $1.id }
        let dt = time - lastTime
        defer { last = now; lastTime = time }
        guard !now.isEmpty, now.map(\.id) == last.map(\.id), dt > 0, dt < Self.maxGap else {
            pending = (0, 0)
            threshold = Self.deadZone
            return nil
        }
        let n = Double(now.count)
        var dx = zip(now, last).reduce(0) { $0 + $1.0.x - $1.1.x } / n * Self.width
        var dy = -zip(now, last).reduce(0) { $0 + $1.0.y - $1.1.y } / n * Self.height

        if threshold > 0 {
            pending.x += dx
            pending.y += dy
            guard (pending.x * pending.x + pending.y * pending.y).squareRoot() > threshold else { return nil }
            threshold = 0   // continue from here: the swallowed travel is not replayed
        }
        if now.count > 1 { return .scroll(dx: dx * Self.scrollGain, dy: dy * Self.scrollGain) }

        let velocity = (dx * dx + dy * dy).squareRoot() / dt   // mm/s
        let gain = min(45, 5 + 0.16 * velocity) * speed        // slow = precise, fast = far
        dx *= gain
        dy *= gain
        return dx == 0 && dy == 0 ? nil : .move(dx: dx, dy: dy)
    }
}
