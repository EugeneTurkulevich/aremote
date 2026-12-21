import Testing
@testable import PointerEngine

private func fingers(_ frames: [(time: Double, contacts: [C])]) -> ClickFingers {
    var f = ClickFingers()
    for frame in frames { f.frame(frame.contacts, time: frame.time) }
    return f
}

@Test func twoFingersRestingApartAreARightClick() {
    let f = fingers([(1.0, [C(id: 1, x: 0.3, y: 0.5), C(id: 2, x: 0.7, y: 0.5)]), (1.2, [C(id: 1, x: 0.3, y: 0.5), C(id: 2, x: 0.7, y: 0.5)])])
    #expect(f.isTwoFingers)
}

@Test func aTouchThatAppearsWithThePressIsNot() {
    let f = fingers([(1.0, [C(id: 1, x: 0.3, y: 0.5)]), (1.25, [C(id: 1, x: 0.3, y: 0.5), C(id: 2, x: 0.7, y: 0.5)]), (1.3, [C(id: 1, x: 0.3, y: 0.5), C(id: 2, x: 0.7, y: 0.5)])])
    #expect(!f.isTwoFingers)
}

@Test func twoTouchesCloseTogetherAreOneFinger() {
    let f = fingers([(1.0, [C(id: 1, x: 0.5, y: 0.5), C(id: 2, x: 0.55, y: 0.52)]), (1.3, [C(id: 1, x: 0.5, y: 0.5), C(id: 2, x: 0.55, y: 0.52)])])
    #expect(!f.isTwoFingers)
}

@Test func oneFingerIsALeftClick() {
    #expect(!fingers([(1.0, [C(id: 1, x: 0.5, y: 0.5)]), (1.3, [C(id: 1, x: 0.5, y: 0.5)])]).isTwoFingers)
    #expect(!fingers([]).isTwoFingers)
}
