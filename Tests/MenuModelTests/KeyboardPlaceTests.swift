import CoreGraphics
import Testing
@testable import MenuModel

private let bottom = CGRect(x: 300, y: 40, width: 800, height: 370), top = CGRect(x: 300, y: 600, width: 800, height: 370)

@Test func theKeyboardLeavesAFieldItCovers() {
    let low = CGRect(x: 400, y: 100, width: 300, height: 40), high = CGRect(x: 400, y: 900, width: 300, height: 40)
    #expect(KeyboardPlace.bottom.avoiding(low, bottom: bottom, top: top) == .top)
    #expect(KeyboardPlace.top.avoiding(high, bottom: bottom, top: top) == .bottom)
}

@Test func theKeyboardStaysWhenNothingIsGained() {
    #expect(KeyboardPlace.top.avoiding(nil, bottom: bottom, top: top) == .top)
    #expect(KeyboardPlace.top.avoiding(CGRect(x: 400, y: 100, width: 300, height: 40), bottom: bottom, top: top) == .top)
    #expect(KeyboardPlace.bottom.avoiding(CGRect(x: 0, y: 100, width: 200, height: 40), bottom: bottom, top: top) == .bottom)   // beside it
    #expect(KeyboardPlace.bottom.avoiding(CGRect(x: 400, y: 0, width: 300, height: 1000), bottom: bottom, top: top) == .bottom)   // under both
}

@Test func inADocumentTheLineWithTheCaretCounts() {
    let line = CGRect(x: 400, y: 100, width: 300, height: 40), page = CGRect(x: 0, y: 0, width: 1000, height: 900)
    #expect(KeyboardPlace.target(field: line, caret: nil) == line)
    #expect(KeyboardPlace.target(field: page, caret: CGRect(x: 50, y: 100, width: 0, height: 18))?.contains(CGPoint(x: 50, y: 110)) == true)
    #expect(KeyboardPlace.target(field: page, caret: .zero) == nil)   // as Chrome answers
    #expect(KeyboardPlace.target(field: page, caret: nil) == nil)
}
