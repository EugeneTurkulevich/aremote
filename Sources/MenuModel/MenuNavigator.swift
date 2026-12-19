import Foundation

public struct MenuItem {
    public enum Icon: Equatable { case symbol(String), file(String) }
    public enum Effect {
        case none
        case open(() -> [MenuItem])    // submenu, built at once
        case load(() -> [MenuItem])    // submenu, built in the background: disk access may block
        case run(() -> Void)           // closes the menu, then runs
        case update(() -> Void)        // runs and refreshes the page
    }

    public let title: String, detail: String?, icon: Icon, checked: Bool, effect: Effect
    public let adjust: ((Int) -> Void)?   // left and right change a value: -1 or 1

    public init(_ title: String, _ icon: Icon, detail: String? = nil, checked: Bool = false, adjust: ((Int) -> Void)? = nil, _ effect: Effect) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.checked = checked
        self.effect = effect
        self.adjust = adjust
    }
}

/// Pages of the on-screen menu and the selection in each. Pure logic, no UI.
public struct MenuNavigator {
    public struct Page {
        public let id = UUID(), title: String
        public fileprivate(set) var items: [MenuItem], selection = 0, loading = false
        fileprivate let reload: (() -> [MenuItem])?
    }

    public enum Outcome {
        case stay
        case load(page: UUID, () -> [MenuItem])   // call it in the background, then fill()
        case close(() -> Void)
    }

    private var pages: [Page]
    public var page: Page { pages[pages.count - 1] }
    public var isRoot: Bool { pages.count == 1 }

    public init(title: String, _ build: @escaping () -> [MenuItem]) {
        pages = [Page(title: title, items: build(), reload: build)]
    }

    public mutating func move(_ delta: Int) {
        let n = page.items.count
        guard n > 0 else { return }
        pages[pages.count - 1].selection = ((page.selection + delta) % n + n) % n
    }

    public mutating func select() -> Outcome {
        guard page.items.indices.contains(page.selection) else { return .stay }
        let item = page.items[page.selection]
        switch item.effect {
        case .none: return .stay
        case let .run(action): return .close(action)
        case let .open(build):
            pages.append(Page(title: item.title, items: build(), reload: build))
            return .stay
        case let .load(build):
            pages.append(Page(title: item.title, items: [], loading: true, reload: nil))
            return .load(page: page.id, build)
        case let .update(action):
            action()
            refresh()
            return .stay
        }
    }

    /// False when the selected item has no value to change: left and right then mean back and select.
    public mutating func adjust(_ step: Int) -> Bool {
        guard page.items.indices.contains(page.selection), let change = page.items[page.selection].adjust else { return false }
        change(step)
        refresh()
        return true
    }

    /// Ignored when the user has already left the page.
    public mutating func fill(page id: UUID, _ items: [MenuItem]) {
        guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[i].items = items
        pages[i].loading = false
    }

    /// False on the root page: there is nowhere to go back to.
    public mutating func back() -> Bool {
        guard !isRoot else { return false }
        pages.removeLast()
        refresh()
        return true
    }

    /// The visible rows, with the selection kept near the middle.
    public func visible(_ rows: Int) -> Range<Int> {
        let n = page.items.count
        let start = max(0, min(page.selection - rows / 2, n - rows))
        return start..<min(n, start + rows)
    }

    private mutating func refresh() {
        guard let reload = page.reload else { return }
        let i = pages.count - 1
        pages[i].items = reload()
        pages[i].selection = max(0, min(pages[i].selection, pages[i].items.count - 1))
    }
}
