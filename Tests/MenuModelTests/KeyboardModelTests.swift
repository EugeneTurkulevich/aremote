import Testing
@testable import MenuModel

private func select(_ key: KeyboardModel.Key, _ k: inout KeyboardModel) {
    for _ in 0..<5 {
        for _ in 0..<12 {
            if k.selected == key { return }
            k.move(dx: 1, dy: 0)
        }
        k.move(dx: 0, dy: 1)
    }
    Issue.record("no key \(key)")
}

@Test(arguments: [KeyboardModel.Layout.uk, .en], [false, true])
func rowsFitTheKeyboard(_ layout: KeyboardModel.Layout, _ symbols: Bool) {
    var k = KeyboardModel(layout: layout)
    if symbols { select(.symbols, &k); _ = k.press() }
    #expect(k.rows.count == 5)
    for row in k.rows { #expect(row[0].x > -0.001 && row.last!.x + row.last!.width < KeyboardModel.width + 0.001) }
}

@Test func ukrainianAlphabetIsComplete() {
    let chars = KeyboardModel(layout: .uk).rows.flatMap { $0 }.compactMap { if case let .char(c) = $0.key { c } else { nil } }
    for c in "абвгґдеєжзиіїйклмнопрстуфхцчшщьюя'" { #expect(chars.contains(String(c)), "\(c)") }
}

@Test func shiftWorksOnceOrLocks() {
    var k = KeyboardModel(layout: .uk)
    select(.shift, &k); _ = k.press()
    select(.char("ї"), &k)
    #expect([k.press(), k.press()] == [.type("Ї"), .type("ї")])
    select(.shift, &k); _ = k.press(); _ = k.press()
    select(.char("ґ"), &k)
    #expect([k.press(), k.press()] == [.type("Ґ"), .type("Ґ")])
}

@Test func goingDownAndUpReturnsToTheSameKey() {
    var k = KeyboardModel(layout: .en)
    select(.char("p"), &k)
    k.move(dx: 0, dy: 1); k.move(dx: 0, dy: 1); k.move(dx: 0, dy: 1)
    #expect(k.selected == .enter)
    k.move(dx: 0, dy: -1); k.move(dx: 0, dy: -1); k.move(dx: 0, dy: -1)
    #expect(k.selected == .char("p"))
}

@Test func switchingLayoutKeepsAValidSelection() {
    var k = KeyboardModel(layout: .uk)
    select(.char("ї"), &k)
    k.switchLayout()
    #expect(k.selected == .char("p"))
    #expect(k.layout == .en)
}
