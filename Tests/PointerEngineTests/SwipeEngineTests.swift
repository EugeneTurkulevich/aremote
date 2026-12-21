import Testing
@testable import PointerEngine

private func run(dx: Double, dy: Double, frames: Int, ids: [Int32] = [1]) -> [SwipeEngine.Direction] {
    var e = SwipeEngine()
    return (0..<frames).compactMap { i in
        e.frame(ids.map { C(id: $0, x: 0.1 + dx * Double(i), y: 0.1 + dy * Double(i)) }, time: 1 + 0.015 * Double(i))
    }
}

@Test func swipeDirections() {
    #expect(run(dx: 0.03, dy: 0, frames: 10) == [.right])
    #expect(run(dx: -0.03, dy: 0, frames: 10) == [.left])
    #expect(run(dx: 0, dy: 0.03, frames: 10) == [.up])
    #expect(run(dx: 0, dy: -0.03, frames: 10) == [.down])
}

@Test func longSwipeRepeats() { #expect(run(dx: 0.02, dy: 0, frames: 42) == [.right, .right, .right]) }
@Test func shortTouchIsNotASwipe() { #expect(run(dx: 0.01, dy: 0, frames: 10).isEmpty) }
@Test func twoFingersAreNotASwipe() { #expect(run(dx: 0.03, dy: 0, frames: 20, ids: [1, 2]).isEmpty) }

@Test func remembersWhereTheFingerTouchedDown() {
    var e = SwipeEngine()
    _ = e.frame([C(id: 1, x: 0.5, y: 0.9)], time: 1)
    _ = e.frame([C(id: 1, x: 0.6, y: 0.5)], time: 1.015)
    #expect(e.startX == 0.5 && e.startY == 0.9)
    _ = e.frame([], time: 1.03)
    #expect(e.startX == nil && e.startY == nil)
    _ = e.frame([C(id: 2, x: 0.1, y: 0.2)], time: 1.045)
    #expect(e.startX == 0.1 && e.startY == 0.2)
}

/// Rests for `rest` seconds, then slides right.
private func restThenSlide(rest: Double, hold: Double) -> [SwipeEngine.Direction] {
    var e = SwipeEngine(hold: hold)
    var out: [SwipeEngine.Direction] = []
    var t = 1.0
    while t < 1 + rest { _ = e.frame([C(id: 1, x: 0.1, y: 0.5)], time: t); t += 0.015 }
    for i in 0..<10 { if let d = e.frame([C(id: 1, x: 0.1 + 0.03 * Double(i), y: 0.5)], time: t) { out.append(d) }; t += 0.015 }
    return out
}

@Test func aSwipeAfterARestCounts() { #expect(restThenSlide(rest: 0.3, hold: 0.2) == [.right]) }
@Test func aFingerThatLandsSlidingDoesNot() {
    #expect(restThenSlide(rest: 0, hold: 0.2).isEmpty)
    #expect(restThenSlide(rest: 0.1, hold: 0.2).isEmpty)
}

@Test func aRestingFingerMayDriftALittle() {
    var e = SwipeEngine(hold: 0.2)
    var out: [SwipeEngine.Direction] = []
    var t = 1.0
    // It rolls 3 mm while it rests, then slides.
    for i in 0..<20 { _ = e.frame([C(id: 1, x: 0.1 + 0.0043 * Double(i), y: 0.5)], time: t); t += 0.015 }
    for i in 0..<10 { if let d = e.frame([C(id: 1, x: 0.2 + 0.03 * Double(i), y: 0.5)], time: t) { out.append(d) }; t += 0.015 }
    #expect(out == [.right])
}

@Test func aSlideThatStopsAndRestsThenCounts() {
    var e = SwipeEngine(hold: 0.2)
    var out: [SwipeEngine.Direction] = []
    var t = 1.0
    for i in 0..<10 { _ = e.frame([C(id: 1, x: 0.1 + 0.03 * Double(i), y: 0.5)], time: t); t += 0.015 }   // lands sliding
    for _ in 0..<20 { _ = e.frame([C(id: 1, x: 0.37, y: 0.5)], time: t); t += 0.015 }                    // stops
    for i in 0..<10 { if let d = e.frame([C(id: 1, x: 0.37, y: 0.4 - 0.03 * Double(i))], time: t) { out.append(d) }; t += 0.015 }
    #expect(out == [.down])
    #expect(e.startX == 0.37)   // the swipe starts where the finger rested
}
@Test func withoutAHoldSwipesCountAtOnce() { #expect(restThenSlide(rest: 0, hold: 0) == [.right]) }

@Test func theFeelFollowsWhereTheFingerLands() {
    func swipe(at x: Double) -> [SwipeEngine.Direction] {
        var e = SwipeEngine { x in x < 0.25 ? (7, 0.2) : (4.5, 0) }
        return (0..<12).compactMap { e.frame([C(id: 1, x: x, y: 0.2 + 0.03 * Double($0))], time: 1 + 0.015 * Double($0)) }
    }
    #expect(swipe(at: 0.1).isEmpty)          // the edge waits for a rest
    #expect(swipe(at: 0.5) == [.up, .up])    // the middle moves at once, in shorter steps
}

@Test func aFlickCountsOnceForEachTouch() {
    var e = SwipeEngine(once: true)
    var t = 1.0
    func slide(_ id: Int32) -> [SwipeEngine.Direction] {
        (0..<42).compactMap { i in t += 0.015; return e.frame([C(id: id, x: 0.1 + 0.02 * Double(i), y: 0.5)], time: t) }
    }
    #expect(slide(1) == [.right])
    #expect(slide(2) == [.right])
    _ = e.frame([C(id: 3, x: 0.1, y: 0.5)], time: t + 0.015)
    t += 0.015
    e.clickChanged()
    #expect(slide(3).isEmpty)   // a press is not a swipe until the finger is lifted
}
