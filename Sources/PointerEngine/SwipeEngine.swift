/// Turns one-finger swipes into arrow steps. A long swipe repeats the step, locked to its first axis.
public struct SwipeEngine {
    public enum Direction { case up, down, left, right }

    private let step: Double   // mm per arrow press

    private var last: PointerEngine.Contact?
    private var lastTime = 0.0
    private var travel = (x: 0.0, y: 0.0)
    private var horizontal: Bool?

    public init(step: Double = 7) { self.step = step }

    /// A press is not a swipe: drop the travel collected so far.
    public mutating func clickChanged() { travel = (0, 0) }

    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) -> Direction? {
        defer { last = contacts.count == 1 ? contacts[0] : nil; lastTime = time }
        guard contacts.count == 1, let last, last.id == contacts[0].id,
              time > lastTime, time - lastTime < PointerEngine.maxGap else {
            travel = (0, 0)
            horizontal = nil
            return nil
        }
        travel.x += (contacts[0].x - last.x) * PointerEngine.width
        travel.y += (contacts[0].y - last.y) * PointerEngine.height
        let isHorizontal = horizontal ?? (abs(travel.x) > abs(travel.y))
        let along = isHorizontal ? travel.x : travel.y
        guard abs(along) >= step else { return nil }
        horizontal = isHorizontal
        travel = (0, 0)
        return isHorizontal ? (along > 0 ? .right : .left) : (along > 0 ? .up : .down)
    }
}
