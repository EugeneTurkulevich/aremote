import Foundation
import Testing
@testable import PointerEngine

private typealias V = AirMouse.Vector
private func rolled(_ degrees: Double) -> V { V(0, sin(degrees * .pi / 360), 0) }
private func pitched(_ degrees: Double) -> V { V(sin(degrees * .pi / 360), 0, 0) }

@Test func angleIsMeasuredFromTheStartWhicheverWayTheRemotePoints() {
    #expect(abs(Tilt.angle(rolled(50), from: rolled(20), .roll) * 180 / .pi - 30) < 0.001)
    #expect(abs(Tilt.angle(pitched(-40), from: pitched(0), .pitch) * 180 / .pi + 40) < 0.001)
    // The sensors never send a negative w: past half a turn the whole quaternion changes its sign.
    #expect(abs(Tilt.angle(V(0, -sin(190.0 * .pi / 360), 0), from: rolled(170), .roll) * 180 / .pi - 20) < 0.001)
}

@Test func dialTurnsBothWaysAndIgnoresAShakyHand() {
    var d = Dial()
    var total = 0
    for a in stride(from: 0.0, through: 9, by: 1) { total += d.motion(attitude: rolled(a)) }
    #expect(total == 0 && d.axis == nil)
    for a in stride(from: 9.0, through: 41, by: 1) { total += d.motion(attitude: rolled(a)) }
    #expect(total == 5 && d.axis == .roll)
    // trembling around a step does not change it back and forth
    for a in [40.0, 41, 39.5, 40.5] { #expect(d.motion(attitude: rolled(a)) == 0) }
    for a in stride(from: 41.0, through: 9, by: -1) { total += d.motion(attitude: rolled(a)) }
    #expect(total == 0)
}

@Test func dialKeepsTheAxisItStartedWith() {
    var d = Dial()
    _ = d.motion(attitude: pitched(0))
    #expect(d.motion(attitude: pitched(11)) == 0 && d.axis == nil)
    #expect(d.motion(attitude: pitched(25)) == 3 && d.axis == .pitch)
    // Back to level and rolled instead: the brightness follows the nose down, the roll does not count.
    #expect(d.motion(attitude: rolled(40)) == -6 && d.axis == .pitch)
    var down = Dial()
    _ = down.motion(attitude: pitched(0))
    #expect(down.motion(attitude: pitched(-25)) == -3)
}

/// Fingers rest while the remote goes to `attitude`; what has built up in one second.
private func tilt(_ e: inout TiltRate, _ attitude: V, fingers: Int, slide: Double = 0) -> Double {
    var sum = 0.0
    for i in 0..<90 {
        let t = 1 + 0.015 * Double(i), tilted = i >= 23
        let x = 0.4 + (tilted ? slide * Double(i - 23) : 0)
        e.frame((0..<fingers).map { C(id: Int32($0), x: x + 0.2 * Double($0), y: 0.5) }, time: t)
        sum += e.motion(attitude: tilted ? attitude : V(0, 0, 0), time: t) ?? 0
    }
    return sum
}

@Test func furtherTiltIsFaster() {
    func run(_ degrees: Double) -> Double {
        var e = TiltRate(.pitch, fingers: 2, deadZone: 8, full: 40, slow: 100, fast: 2000)
        return tilt(&e, pitched(degrees), fingers: 2)
    }
    #expect(run(5) == 0)
    #expect(run(10) > 50 && run(30) > run(10) * 3 && run(-30) == -run(30))
}

@Test func tiltNeedsTheRightNumberOfRestingFingers() {
    var one = TiltRate(.pitch, fingers: 2, deadZone: 8, full: 40, slow: 100, fast: 2000)
    #expect(tilt(&one, pitched(30), fingers: 1) == 0)
    var sliding = TiltRate(.pitch, fingers: 2, deadZone: 8, full: 40, slow: 100, fast: 2000)
    let free = tilt(&sliding, pitched(30), fingers: 2, slide: 0.02)
    #expect(free < 200 && !sliding.isTilting)
}

@Test func scrollGoesOneWayAtATime() {
    var e = TiltScroll(), time = 1.0
    func hold(_ q: V, _ seconds: Double) -> (x: Double, y: Double) {
        var x = 0.0, y = 0.0
        for _ in 0..<Int(seconds / 0.015) {
            time += 0.015
            e.frame([C(id: 1, x: 0.4, y: 0.5), C(id: 2, x: 0.6, y: 0.5)], time: time)
            if let d = e.motion(attitude: q, time: time) { x += d.dx; y += d.dy }
        }
        return (x, y)
    }
    #expect(hold(V(0, 0, 0), 0.4) == (0, 0))
    let down = hold(pitched(-25), 0.5)
    #expect(down.x == 0 && down.y < -50)
    // nose down and rolled as well: still only down
    let both = hold(V(pitched(-25).x, rolled(30).y, 0), 0.5)
    #expect(both.x == 0 && both.y < -50)
    #expect(hold(V(0, 0, 0), 0.1) == (0, 0))
    let right = hold(rolled(30), 0.5)
    #expect(right.x < -50 && right.y == 0)
}
