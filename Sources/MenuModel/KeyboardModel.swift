/// The on-screen keyboard: keys, selection, shift and layouts. Pure logic, no UI.
public struct KeyboardModel {
    public enum Key: Equatable { case char(String), space, delete, enter, left, right, shift, layout, symbols }
    public enum Layout: String { case uk, en }
    public enum Shift { case off, once, locked }
    public enum Output: Equatable { case none, type(String), delete, enter, left, right }

    public struct Cell {
        public let key: Key, x: Double, width: Double   // in units; a row is KeyboardModel.width wide
        var center: Double { x + width / 2 }
    }

    public static let width = 12.0

    public private(set) var layout: Layout, shift = Shift.off, symbols = false
    public private(set) var row = 2, column = 0
    private var anchor = 0.0   // keeps vertical moves in one column, although rows differ

    public init(layout: Layout) {
        self.layout = layout
        anchor = rows[row][column].center
    }

    public var selected: Key { rows[row][column].key }

    public var rows: [[Cell]] {
        let letters: [[Cell]]
        if symbols {
            letters = [Self.line("!@#$%^&*()", 1.2), Self.line("-_=+[]{}\\|", 1.2),
                       Self.line(";:'\"<>/?", 1.2, after: [(.delete, 2.4)])]
        } else if layout == .uk {
            letters = [Self.line("йцукенгшщзхї", 1), Self.line("фівапролджєґ", 1),
                       Self.line("ячсмитьбю'", 1, before: [(.shift, 1)], after: [(.delete, 1)])]
        } else {
            letters = [Self.line("qwertyuiop", 1.2), Self.line("asdfghjkl", 1.2),
                       Self.line("zxcvbnm", 1.2, before: [(.shift, 1.8)], after: [(.delete, 1.8)])]
        }
        return [Self.line("1234567890", 1.2)] + letters + [Self.line("", 1, before: [
            (.layout, 1.4), (.symbols, 1.4), (.char(","), 1), (.space, 3.6), (.char("."), 1), (.left, 1), (.right, 1), (.enter, 1.6),
        ])]
    }

    private static func line(_ chars: String, _ w: Double, before: [(Key, Double)] = [], after: [(Key, Double)] = []) -> [Cell] {
        let keys = before + chars.map { (Key.char(String($0)), w) } + after
        var x = (width - keys.reduce(0) { $0 + $1.1 }) / 2
        return keys.map { key, w in
            defer { x += w }
            return Cell(key: key, x: x, width: w)
        }
    }

    public mutating func move(dx: Int, dy: Int) {
        let rows = rows
        if dy != 0 {
            row = (row + dy + rows.count) % rows.count
            column = nearest(in: rows[row])
        }
        if dx != 0 {
            column = (column + dx + rows[row].count) % rows[row].count
            anchor = rows[row][column].center
        }
    }

    private func nearest(in cells: [Cell]) -> Int {
        cells.indices.min { abs(cells[$0].center - anchor) < abs(cells[$1].center - anchor) } ?? 0
    }

    /// Text on the key as it would be typed now.
    public func text(_ char: String) -> String { shift == .off || symbols ? char : char.uppercased() }

    public mutating func press() -> Output {
        switch selected {
        case let .char(c):
            let text = text(c)
            if shift == .once { shift = .off }
            return .type(text)
        case .space: return .type(" ")
        case .delete: return .delete
        case .enter: return .enter
        case .left: return .left
        case .right: return .right
        case .shift: shift = shift == .off ? .once : shift == .once ? .locked : .off
        case .layout: switchLayout()
        case .symbols:
            symbols.toggle()
            column = nearest(in: rows[row])
        }
        return .none
    }

    public mutating func switchLayout() {
        layout = layout == .uk ? .en : .uk
        symbols = false
        column = nearest(in: rows[row])
    }
}
