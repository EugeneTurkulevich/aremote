/// Tells a right click, two fingers resting apart like on a Mac trackpad, from a press that only looks like two touches:
/// a fingertip flattened by the press may show up as a second touch next to the first, just as the click comes.
public struct ClickFingers {
    /// s a second finger must already rest, and mm it must be away from the other one.
    static let settle = 0.1, apart = 8.0

    private var since: [Int32: Double] = [:]   // when each touch began
    private var now: [PointerEngine.Contact] = []
    private var time = 0.0

    public init() {}

    /// `contacts` holds only fingers that touch the surface.
    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) {
        since = Dictionary(uniqueKeysWithValues: contacts.map { ($0.id, since[$0.id] ?? time) })
        now = contacts
        self.time = time
    }

    public var isTwoFingers: Bool {
        let settled = now.filter { time - (since[$0.id] ?? time) >= Self.settle }
        return settled.indices.contains { i in
            settled.indices.contains { j in j > i && Self.distance(settled[i], settled[j]) >= Self.apart }
        }
    }

    /// For the log: each touch with its age and place.
    public var description: String {
        now.map { c in
            "#\(c.id) \(Int(((time - (since[c.id] ?? time)) * 1000).rounded()))ms (\(Int(c.x * PointerEngine.width)),\(Int(c.y * PointerEngine.height)))mm"
        }.joined(separator: " ")
    }

    static func distance(_ a: PointerEngine.Contact, _ b: PointerEngine.Contact) -> Double {
        let dx = (a.x - b.x) * PointerEngine.width, dy = (a.y - b.y) * PointerEngine.height
        return (dx * dx + dy * dy).squareRoot()
    }
}
