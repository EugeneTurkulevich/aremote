import Testing
@testable import PointerEngine

private typealias V = AirMouse.Vector
private let flat = V(0, 0, 0)

/// The finger lies still and the remote turns at a steady rate, 15 ms per report. Returns the whole path.
private func aim(_ e: inout AirMouse, _ rate: V, attitude: V = flat, start: Double = 1, seconds: Double = 0.6, finger: Bool = true) -> (x: Double, y: Double) {
    var x = 0.0, y = 0.0
    for i in 0..<Int(seconds / 0.015) {
        let t = start + 0.015 * Double(i)
        if finger { e.frame([C(id: 1, x: 0.5, y: 0.5)], time: t) }
        if let d = e.motion(attitude: attitude, rate: rate, time: t) { x += d.dx; y += d.dy }
    }
    return (x, y)
}

@Test func turningLeftMovesLeftAndNoseUpMovesUp() {
    var e = AirMouse()
    let left = aim(&e, V(0, 0, 0.5))
    #expect(left.x < -50 && abs(left.y) < 0.001)
    e.reset()
    let up = aim(&e, V(0.5, 0, 0))
    #expect(up.y < -50 && abs(up.x) < 0.001)
}

@Test func nothingMovesWithoutAFinger() {
    var e = AirMouse()
    #expect(aim(&e, V(0, 0, 1), finger: false) == (0, 0))
}

@Test func liftingTheFingerStopsAtOnce() {
    var e = AirMouse()
    _ = aim(&e, V(0, 0, 1))
    e.frame([], time: 1.6)
    #expect(e.motion(attitude: flat, rate: V(0, 0, 1), time: 1.605) == nil && !e.isAiming)
}

@Test func sensorNoiseDoesNotMoveTheCursor() {
    var e = AirMouse()
    #expect(aim(&e, V(0.002, 0, 0.002), seconds: 3) == (0, 0))
}

@Test func slidingFingerTakesOver() {
    var e = AirMouse()
    _ = aim(&e, flat)
    #expect(e.isAiming)
    for i in 1...10 { e.frame([C(id: 1, x: 0.5 + 0.02 * Double(i), y: 0.5)], time: 1.6 + 0.015 * Double(i)) }
    #expect(!e.isAiming)
}

@Test func touchpadIsLeftAloneWhenTheSensorsAreSilent() {
    var e = AirMouse()
    for i in 0..<60 { e.frame([C(id: 1, x: 0.5, y: 0.5)], time: 1 + 0.015 * Double(i)) }
    #expect(!e.isAiming)
}

@Test func aRemoteHeldOnItsSideStillMovesStraight() {
    // Rolled by 90 degrees about its nose: turning left in the room is now a turn about its own x axis.
    let rolled = V(0, 0.5.squareRoot(), 0)
    let own = AirMouse.rotate(V(0, -rolled.y, 0), V(0, 0, 0.5))
    var e = AirMouse()
    let p = aim(&e, own, attitude: rolled)
    #expect(p.x < -50 && abs(p.y) < 0.001)
}

@Test func pressingDoesNotShiftTheCursorButDraggingWorks() {
    var e = AirMouse()
    _ = aim(&e, flat)
    e.clickChanged()
    #expect(aim(&e, V(0.2, 0, 0), start: 1.6, seconds: 0.1) == (0, 0))
    #expect(aim(&e, V(0.5, 0, 0), start: 1.7).y < -50)
}
