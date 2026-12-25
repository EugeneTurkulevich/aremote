import Testing
@testable import PointerEngine

/// Frames every 10 ms from `start` for `seconds`; `contacts` gets the time since the start.
private func run(_ s: inout StaleContacts, from start: Double, for seconds: Double, _ contacts: (Double) -> [C]) -> [C] {
    var out: [C] = []
    for i in 0...Int((seconds * 100).rounded()) {
        let t = Double(i) / 100
        out = s.frame(contacts(t), time: start + t)
    }
    return out
}

private let ghost = C(id: 7, x: 0.5, y: 0.05)

@Test func aFrozenTouchIsLeftOutWhileAnotherFingerMoves() {
    var s = StaleContacts()
    let out = run(&s, from: 1, for: 1.5) { t in [ghost, C(id: 1, x: 0.2 + 0.3 * t, y: 0.6)] }
    #expect(out.map(\.id) == [1] && s.dropped == [7])
    // It stays out when the finger leaves and another one comes after a pause.
    #expect(s.frame([ghost], time: 2.6).isEmpty)
    #expect(s.frame([ghost, C(id: 2, x: 0.4, y: 0.4)], time: 9).map(\.id) == [2])
}

@Test func twoFingersThatScrollBothCount() {
    var s = StaleContacts()
    let out = run(&s, from: 1, for: 3) { t in [C(id: 1, x: 0.3, y: 0.2 + 0.2 * t), C(id: 2, x: 0.7, y: 0.2 + 0.2 * t)] }
    #expect(out.count == 2 && s.dropped.isEmpty)
}

@Test func fingersRestingTogetherBothCount() {
    var s = StaleContacts()
    let out = run(&s, from: 1, for: 5) { _ in [C(id: 1, x: 0.3, y: 0.5), C(id: 2, x: 0.7, y: 0.5)] }
    #expect(out.count == 2 && s.dropped.isEmpty)
}

@Test func aTouchThatMovesAgainComesBack() {
    var s = StaleContacts()
    _ = run(&s, from: 1, for: 1.5) { t in [ghost, C(id: 1, x: 0.2 + 0.3 * t, y: 0.6)] }
    #expect(s.dropped == [7])
    let out = s.frame([C(id: 7, x: 0.5, y: 0.2), C(id: 1, x: 0.65, y: 0.6)], time: 2.51)
    #expect(out.count == 2 && s.dropped.isEmpty)
}

@Test func aFingerThatRestedBeforeAPauseIsNotLeftOutAtOnce() {
    var s = StaleContacts()
    _ = run(&s, from: 1, for: 2) { _ in [C(id: 1, x: 0.5, y: 0.5)] }
    // No frames for a while, then the same finger with another one that moves quickly.
    let out = run(&s, from: 10, for: 0.3) { t in [C(id: 1, x: 0.5, y: 0.5), C(id: 2, x: 0.2 + t, y: 0.5)] }
    #expect(out.count == 2 && s.dropped.isEmpty)
}

@Test func aTouchThatTremblesIsStillFrozen() {
    var s = StaleContacts()
    let out = run(&s, from: 1, for: 1.5) { t in
        [C(id: 7, x: 0.965 + (Int(t * 100) % 2 == 0 ? 0.008 : 0), y: 0.11), C(id: 1, x: 0.2 + 0.3 * t, y: 0.6)]
    }
    #expect(out.map(\.id) == [1])
}

@Test func aFrozenTouchThatFlickersIsLeftOutAtOnceWhenItIsBack() {
    var s = StaleContacts()
    _ = run(&s, from: 1, for: 1.5) { t in [ghost, C(id: 1, x: 0.2 + 0.3 * t, y: 0.6)] }
    #expect(s.frame([C(id: 1, x: 0.65, y: 0.6)], time: 2.51).count == 1 && s.dropped.isEmpty)
    #expect(s.frame([C(id: 1, x: 0.65, y: 0.6), C(id: 3, x: 0.51, y: 0.06)], time: 2.52).map(\.id) == [1])
    // A finger put there slides away and counts again; long after, the place is forgotten.
    #expect(s.frame([C(id: 1, x: 0.65, y: 0.6), C(id: 3, x: 0.6, y: 0.2)], time: 2.53).count == 2)
    #expect(s.frame([], time: 3).isEmpty)
    #expect(s.frame([C(id: 4, x: 0.5, y: 0.05)], time: 60).count == 1)
}

@Test func touchesThatLieStillForAMinuteAreLeftOut() {
    var s = StaleContacts()
    let lying = [C(id: 1, x: 0.21, y: 0.9), C(id: 2, x: 0.97, y: 0.1)]
    #expect(run(&s, from: 1, for: 59) { _ in lying }.count == 2)
    #expect(run(&s, from: 60, for: 2) { _ in lying }.isEmpty)
}
