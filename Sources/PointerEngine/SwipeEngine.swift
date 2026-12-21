import Foundation

/// Turns one-finger swipes into arrow steps. A long swipe repeats the step, locked to its first axis.
public struct SwipeEngine {
    public enum Direction { case up, down, left, right }

    /// For one touch, chosen where the finger lands: mm per arrow press, and s it rests before a swipe counts (0: at once).
    public typealias Feel = (step: Double, hold: Double)
    private let feel: (_ x: Double) -> Feel
    private let once: Bool   // one step for each touch, however long the swipe
    private var isDone = false
    private var step = 7.0, hold = 0.0

    /// mm a resting finger may still drift: holding it on one point is hard, it rolls a little as it lands.
    static let stillness = 4.0

    private var last: PointerEngine.Contact?
    private var lastTime = 0.0
    private var travel = (x: 0.0, y: 0.0)
    private var horizontal: Bool?
    private var touchedAt = 0.0
    private var origin: PointerEngine.Contact?   // where the finger rests while waiting
    private var armed = true

    /// Where the swipe starts: where the finger touched down, or where it rested when a rest is needed.
    /// 0 at the left and at the bottom of the touchpad, 1 at the right and at the top.
    public private(set) var startX: Double?, startY: Double?

    public init(step: Double = 7, hold: Double = 0, once: Bool = false) {
        feel = { _ in (step, hold) }
        self.once = once
    }

    /// `feel` gets where the finger landed, 0 at the left of the touchpad and 1 at the right.
    public init(feel: @escaping (_ x: Double) -> Feel) {
        self.feel = feel
        once = false
    }

    /// A press is not a swipe: drop the travel collected so far, and with `once` the rest of the touch too.
    public mutating func clickChanged() {
        travel = (0, 0)
        isDone = once
    }

    public mutating func frame(_ contacts: [PointerEngine.Contact], time: Double) -> Direction? {
        defer { last = contacts.count == 1 ? contacts[0] : nil; lastTime = time }
        if contacts.count != 1 {
            (startX, startY) = (nil, nil)
        } else if last?.id != contacts[0].id {
            (startX, startY) = (contacts[0].x, contacts[0].y)
            (step, hold) = feel(contacts[0].x)
            isDone = false
            (touchedAt, origin, armed) = (time, contacts[0], hold == 0)
        }
        guard contacts.count == 1, let last, last.id == contacts[0].id,
              time > lastTime, time - lastTime < PointerEngine.maxGap else {
            travel = (0, 0)
            horizontal = nil
            return nil
        }
        // A finger that lands already sliding is brushing past: only one that rests first means a swipe.
        // Moving on starts the wait again from where the finger is: a brush never stays long enough to count.
        if !armed {
            guard let origin else { return nil }
            let drift = (pow((contacts[0].x - origin.x) * PointerEngine.width, 2) + pow((contacts[0].y - origin.y) * PointerEngine.height, 2)).squareRoot()
            if drift > Self.stillness {
                (self.origin, touchedAt) = (contacts[0], time)
            } else if time - touchedAt >= hold {
                armed = true
                travel = (0, 0)
                (startX, startY) = (contacts[0].x, contacts[0].y)   // the swipe starts where the finger rested
            }
            return nil
        }
        guard !isDone else { return nil }
        travel.x += (contacts[0].x - last.x) * PointerEngine.width
        travel.y += (contacts[0].y - last.y) * PointerEngine.height
        let isHorizontal = horizontal ?? (abs(travel.x) > abs(travel.y))
        let along = isHorizontal ? travel.x : travel.y
        guard abs(along) >= step else { return nil }
        horizontal = isHorizontal
        isDone = once
        travel = (0, 0)
        return isHorizontal ? (along > 0 ? .right : .left) : (along > 0 ? .up : .down)
    }
}
