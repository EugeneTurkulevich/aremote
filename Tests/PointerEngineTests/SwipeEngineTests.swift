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
    #expect(e.startY == 0.9)
    _ = e.frame([], time: 1.03)
    #expect(e.startY == nil)
    _ = e.frame([C(id: 2, x: 0.5, y: 0.2)], time: 1.045)
    #expect(e.startY == 0.2)
}
