import Testing
@testable import MenuModel

private func leaf(_ t: String) -> MenuItem { MenuItem(t, .symbol("x"), .none) }

@Test func selectionWraps() {
    var m = MenuNavigator(title: "r") { ["a", "b", "c"].map(leaf) }
    m.move(-1)
    #expect(m.page.selection == 2)
    m.move(1)
    #expect(m.page.selection == 0)
}

@Test func backReturnsToTheSameRow() {
    var m = MenuNavigator(title: "r") { [leaf("a"), MenuItem("sub", .symbol("x"), .open { [leaf("z")] })] }
    m.move(1)
    _ = m.select()
    #expect(m.page.title == "sub")
    let returned = m.back()
    #expect(returned)
    #expect(m.page.selection == 1)
    let returnedAgain = m.back()
    #expect(!returnedAgain)
}

@Test func updateRefreshesThePage() {
    var on = false
    var m = MenuNavigator(title: "r") { [MenuItem("t", .symbol("x"), checked: on, .update { on.toggle() })] }
    _ = m.select()
    #expect(m.page.items[0].checked)
}

@Test func adjustChangesOnlyValueItems() {
    var value = 5
    var m = MenuNavigator(title: "r") { [leaf("a"), MenuItem("v", .symbol("x"), detail: "\(value)", adjust: { value += $0 }, .open { [leaf("z")] })] }
    let plain = m.adjust(1)
    #expect(!plain && value == 5)
    m.move(1)
    let changed = m.adjust(-1)
    #expect(changed && value == 4)
    #expect(m.page.items[1].detail == "4" && m.page.selection == 1)
    _ = m.select()   // such an item may still open a page
    #expect(m.page.title == "v")
}

@Test func lateLoadIsIgnoredAfterLeaving() {
    var m = MenuNavigator(title: "r") { [MenuItem("dir", .symbol("x"), .load { [leaf("f")] })] }
    guard case let .load(id, build) = m.select() else { Issue.record("expected load"); return }
    #expect(m.page.loading)
    _ = m.select()   // empty page: must not crash
    var left = m
    let leftPage = left.back()
    #expect(leftPage)
    left.fill(page: id, build())
    #expect(left.page.items[0].title == "dir")
    m.fill(page: id, build())
    #expect(!m.page.loading && m.page.items[0].title == "f")
}

@Test func visibleWindowFollowsSelection() {
    var m = MenuNavigator(title: "r") { (0..<20).map { leaf("\($0)") } }
    #expect(m.visible(9) == 0..<9)
    m.move(10)
    #expect(m.visible(9) == 6..<15)
    m.move(9)
    #expect(m.visible(9) == 11..<20)
    #expect(MenuNavigator(title: "r") { [leaf("a")] }.visible(9) == 0..<1)
}
