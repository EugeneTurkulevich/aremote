/// Leaves out a touch that lies frozen while another finger moves. The remote now and then keeps reporting a finger
/// that has left, and with it every move of one finger would scroll. Pure logic, no system calls.
public struct StaleContacts {
    /// A touch that stayed within `still` mm for `after` s is left out once another one has gone `travel` mm meanwhile.
    /// Fingers that rest together, as for a right click or a tilt, stay: none of them moves.
    /// The one the remote invents trembles by about half a millimetre.
    static let still = 1.5, after = 1.0, travel = 3.0
    /// Such a touch flickers: it ends and begins again at the same place. For this long, s, it is left out from the start there.
    static let memory = 30.0
    /// A touch that has not moved for this long, s, is left out whatever the others do: no finger lies that still,
    /// and while the remote sees one it keeps its motion sensors on and does not fall asleep.
    static let idle = 60.0
    static let maxGap = 0.5   // s; after a longer pause the fingers are new ones

    private struct Track {
        var anchor: PointerEngine.Contact, since: Double
        var others: [Int32: PointerEngine.Contact] = [:]   // where the other touches were when they were first seen meanwhile
    }

    private var tracks: [Int32: Track] = [:]
    private var lastTime = 0.0
    private var places: [(at: PointerEngine.Contact, until: Double)] = []   // where touches that were left out have ended
    /// Left out now. A touch comes back when it moves, and is forgotten when it ends.
    public private(set) var dropped: Set<Int32> = []

    public init() {}

    /// `contacts` holds only fingers that touch the surface. Returns those that count.
    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) -> [PointerEngine.Contact] {
        // Frames stop while nothing changes: what rested before the pause says nothing about now, what was left out stays so.
        if time - lastTime > Self.maxGap { tracks = tracks.filter { dropped.contains($0.key) } }
        lastTime = time
        places.removeAll { $0.until < time }
        for (id, t) in tracks where !contacts.contains(where: { $0.id == id }) {
            if dropped.remove(id) != nil { places.append((t.anchor, time + Self.memory)) }
            tracks[id] = nil
        }
        for c in contacts {
            guard var t = tracks[c.id] else {
                tracks[c.id] = Track(anchor: c, since: time)
                if places.contains(where: { ClickFingers.distance(c, $0.at) <= Self.still }) { dropped.insert(c.id) }
                continue
            }
            guard ClickFingers.distance(c, t.anchor) <= Self.still else {
                tracks[c.id] = Track(anchor: c, since: time)
                dropped.remove(c.id)
                continue
            }
            var moved = false
            for o in contacts where o.id != c.id && !dropped.contains(o.id) {
                if let start = t.others[o.id] { moved = moved || ClickFingers.distance(o, start) >= Self.travel }
                else { t.others[o.id] = o }
            }
            tracks[c.id] = t
            if moved && time - t.since >= Self.after || time - t.since >= Self.idle { dropped.insert(c.id) }
        }
        return contacts.filter { !dropped.contains($0.id) }
    }

    /// For the log: each touch with its place, and whether it is left out.
    public func description(_ contacts: [PointerEngine.Contact]) -> String {
        contacts.map { c in
            "#\(c.id) (\((c.x * PointerEngine.width * 10).rounded() / 10),\((c.y * PointerEngine.height * 10).rounded() / 10))mm"
                + (dropped.contains(c.id) ? " stale" : "")
        }.joined(separator: " ")
    }
}
