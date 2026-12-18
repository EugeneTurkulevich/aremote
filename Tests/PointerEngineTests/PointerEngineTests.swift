import Testing
@testable import PointerEngine

typealias C = PointerEngine.Contact

/// Feeds a straight swipe, 15 ms per frame, and returns everything that came out.
func swipe(_ e: inout PointerEngine, ids: [Int32] = [1], dx: Double, dy: Double, frames: Int, start: Double = 1) -> [PointerEngine.Output] {
    (0..<frames).compactMap { i in
        e.frame(ids.map { C(id: $0, x: 0.3 + dx * Double(i), y: 0.3 + dy * Double(i)) }, time: start + 0.015 * Double(i))
    }
}

@Test func fingerUpMovesCursorUp() {
    var e = PointerEngine()
    let out = swipe(&e, dx: 0, dy: 0.02, frames: 10)
    #expect(!out.isEmpty)
    for case let .move(dx, dy) in out { #expect(dx == 0 && dy < 0) }
}

@Test func tinyJitterIsIgnored() {
    var e = PointerEngine()
    #expect(swipe(&e, dx: 0.0005, dy: 0, frames: 10).isEmpty)
}

@Test func twoFingersScrollInsteadOfMoving() {
    var e = PointerEngine()
    let out = swipe(&e, ids: [1, 2], dx: 0, dy: -0.02, frames: 10)
    #expect(!out.isEmpty)
    for o in out { guard case let .scroll(_, dy) = o, dy > 0 else { Issue.record("\(o)"); return } }
}

@Test func liftingAndLandingElsewhereDoesNotJump() {
    var e = PointerEngine()
    _ = swipe(&e, dx: 0.02, dy: 0, frames: 10)
    _ = e.frame([], time: 1.2)
    #expect(e.frame([C(id: 1, x: 0.95, y: 0.95)], time: 1.215) == nil)
}

@Test func secondFingerDoesNotJump() {
    var e = PointerEngine()
    _ = swipe(&e, dx: 0.02, dy: 0, frames: 10)
    #expect(e.frame([C(id: 1, x: 0.5, y: 0.3), C(id: 2, x: 0.9, y: 0.9)], time: 1.15) == nil)
}

@Test func pressHoldsCursorStill() {
    var e = PointerEngine()
    _ = swipe(&e, dx: 0.02, dy: 0, frames: 10)
    e.clickChanged()
    #expect(e.frame([C(id: 1, x: 0.50, y: 0.3)], time: 1.15) == nil)
}

@Test func fasterSwipeGoesFurtherOverTheSameDistance() {
    func total(_ step: Double, _ n: Int) -> Double {
        var e = PointerEngine()
        return swipe(&e, dx: step, dy: 0, frames: n).reduce(0) { if case let .move(dx, _) = $1 { $0 + dx } else { $0 } }
    }
    #expect(total(0.04, 11) > 1.5 * total(0.01, 41))
}
