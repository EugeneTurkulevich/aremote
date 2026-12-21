import Testing
@testable import PointerEngine

/// Touches for `frames` frames of 15 ms, sliding by `dx` in each, then lifts the finger.
private func touch(_ e: inout TapEngine, x: Double = 0.1, dx: Double = 0, frames: Int, ids: [Int32] = [1], click: Bool = false) -> Double? {
    for i in 0..<frames {
        #expect(e.frame(ids.map { C(id: $0, x: x + dx * Double(i), y: 0.5) }, time: 1 + 0.015 * Double(i)) == nil)
        if click, i == frames / 2 { e.clickChanged() }
    }
    return e.frame([], time: 1 + 0.015 * Double(frames))
}

@Test func aShortTouchIsATapWhereItLanded() {
    var e = TapEngine()
    #expect(touch(&e, x: 0.06, frames: 8) == 0.06)
    #expect(touch(&e, x: 0.95, frames: 8) == 0.95)
    #expect(e.frame([], time: 2) == nil)   // only once
}

@Test func swipesRestsPressesAndTwoFingersAreNotTaps() {
    var e = TapEngine()
    #expect(touch(&e, dx: 0.03, frames: 8) == nil)
    #expect(touch(&e, frames: 40) == nil)
    #expect(touch(&e, frames: 8, click: true) == nil)   // the press has already turned the photo
    #expect(touch(&e, frames: 8, ids: [1, 2]) == nil)
    #expect(touch(&e, frames: 8) == 0.1)                // and the next touch is a new one
}
