/// A short touch that neither slides nor presses the touchpad.
public struct TapEngine {
    /// s and mm: a longer touch is a finger at rest, a wider one a swipe.
    static let longest = 0.4, stillness = 3.0

    private var start: (contact: PointerEngine.Contact, time: Double)?
    private var isSpoiled = false   // until every finger is lifted

    public init() {}

    /// A press does its own work: the touch it belongs to is not a tap as well.
    public mutating func clickChanged() { if start != nil { spoil() } }

    private mutating func spoil() { (start, isSpoiled) = (nil, true) }

    /// `contacts` holds only fingers that touch the surface. Returns where the finger landed, once it is lifted.
    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) -> Double? {
        guard let first = contacts.first else {
            defer { (start, isSpoiled) = (nil, false) }
            return start.flatMap { time - $0.time <= Self.longest ? $0.contact.x : nil }
        }
        guard !isSpoiled else { return nil }
        guard let start else {
            if contacts.count == 1 { self.start = (first, time) } else { spoil() }
            return nil
        }
        let dx = (first.x - start.contact.x) * PointerEngine.width, dy = (first.y - start.contact.y) * PointerEngine.height
        if contacts.count > 1 || first.id != start.contact.id || time - start.time > Self.longest
            || (dx * dx + dy * dy).squareRoot() > Self.stillness { spoil() }
        return nil
    }
}
