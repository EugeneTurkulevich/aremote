import Foundation
import Testing
@testable import PointerEngine

private typealias V = AirMouse.Vector

/// A resting finger and `seconds` of movement, given as the rate to the right and up, rad/s. Returns the steps.
private func crank(_ e: inout Crank, seconds: Double, _ move: (Double) -> (right: Double, up: Double)) -> Int {
    var steps = 0
    for i in 0..<Int((seconds + 0.3) / 0.015) {
        let t = 0.015 * Double(i), m: (right: Double, up: Double) = t < 0.3 ? (0, 0) : move(t - 0.3)
        e.frame([C(id: 1, x: 0.5, y: 0.5)], time: 1 + t)
        steps += e.motion(attitude: V(0, 0, 0), rate: V(m.up, 0, -m.right), time: 1 + t)
    }
    return steps
}

/// `turns` a second, positive clockwise.
private func circle(_ turns: Double, size: Double = 0.17) -> (Double) -> (right: Double, up: Double) {
    { t in let a = 2 * .pi * turns * t, v = size * 2 * .pi * abs(turns); return (v * cos(a), -v * sin(a)) }
}

@Test func circlesCountByDirectionAndSpeed() {
    var a = Crank(), b = Crank(), c = Crank()
    let slow = crank(&a, seconds: 4, circle(0.75)), fast = crank(&b, seconds: 4, circle(1.5)), back = crank(&c, seconds: 4, circle(-0.75))
    #expect((8...11).contains(slow) && fast > 2 * slow && back == -slow)
}

@Test func circleSizeDoesNotMatter() {
    var a = Crank(), b = Crank()
    #expect(crank(&a, seconds: 4, circle(1, size: 0.12)) == crank(&b, seconds: 4, circle(1, size: 0.4)))
}

@Test func wavingBackAndForthIsNotACircle() {
    for tilt in [0.0, 0.5, 1.2] {
        var e = Crank()
        #expect(crank(&e, seconds: 5) { t in let v = 2 * sin(2 * .pi * t); return (v * cos(tilt), v * sin(tilt)) } == 0)
    }
}

@Test func aSingleArcIsNotEnough() {
    var e = Crank()
    #expect(crank(&e, seconds: 0.5, circle(1)) == 0 && !e.isTurning)
}
