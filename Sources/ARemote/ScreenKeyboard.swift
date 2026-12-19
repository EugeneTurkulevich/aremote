import AppKit
import MenuModel
import SwiftUI

/// The on-screen keyboard window. Typing goes to the app behind it.
final class ScreenKeyboard {
    var onClose: () -> Void = {}
    private(set) var isOpen = false

    private var model = KeyboardModel(layout: UserDefaults.standard.string(forKey: "keyboardLayout").flatMap(KeyboardModel.Layout.init)
        ?? (interfaceLanguage == "uk" ? .uk : .en))
    private var idle: Timer?
    private let host: NSHostingView<KeyboardView>
    private lazy var holder = PanelHolder { [host] in makeOverlay(host) }

    init() {
        host = NSHostingView(rootView: KeyboardView(model: model))
        host.sizingOptions = []
    }

    func open() {
        guard !isOpen else { return }
        isOpen = true
        model = KeyboardModel(layout: model.layout)
        let panel = holder.ready()
        if let f = activeScreen()?.visibleFrame {
            let s = KeyboardView.size
            panel.setFrame(NSRect(x: f.midX - s.width / 2, y: f.minY + 40, width: s.width, height: s.height), display: true)
        }
        show()
        panel.orderFrontRegardless()
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        idle?.invalidate()
        holder.panel.orderOut(nil)
        onClose()
    }

    func move(dx: Int, dy: Int) { model.move(dx: dx, dy: dy); show() }

    func press() -> KeyboardModel.Output {
        let result = model.press()
        show()
        return result
    }

    func switchLayout() { model.switchLayout(); show() }

    private func show() {
        host.rootView = KeyboardView(model: model)
        UserDefaults.standard.set(model.layout.rawValue, forKey: "keyboardLayout")
        idle?.invalidate()
        let t = Timer(timeInterval: 90, repeats: false) { [weak self] _ in self?.close() }
        RunLoop.main.add(t, forMode: .common)
        idle = t
    }
}

struct KeyboardView: View {
    static let unit = 66.0, rowHeight = 60.0, padding = 18.0, footer = 34.0
    static let size = CGSize(width: KeyboardModel.width * unit + 2 * padding, height: 5 * rowHeight + 2 * padding + footer)
    let model: KeyboardModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.rows.enumerated()), id: \.offset) { r, cells in
                HStack(spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { c, cell in
                        key(cell.key, selected: r == model.row && c == model.column)
                            .frame(width: cell.width * Self.unit, height: Self.rowHeight)
                    }
                }
                .frame(width: KeyboardModel.width * Self.unit)
            }
            Text(tr("Play or click: type  ·  Siri: language  ·  Menu or TV: close"))
                .font(.system(size: 13)).foregroundStyle(.secondary).frame(height: Self.footer)
        }
        .padding(Self.padding)
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func key(_ key: KeyboardModel.Key, selected: Bool) -> some View {
        let active = key == .shift && model.shift != .off || key == .symbols && model.symbols
        return RoundedRectangle(cornerRadius: 10)
            .fill(selected ? Color.accentColor : Color.white.opacity(active ? 0.35 : 0.12))
            .overlay(label(key).foregroundStyle(.white))
            .scaleEffect(selected ? 1.06 : 1)
            .padding(3)
    }

    @ViewBuilder private func label(_ key: KeyboardModel.Key) -> some View {
        switch key {
        case let .char(c): Text(model.text(c)).font(.system(size: 25))
        case .space: Text(tr("space")).font(.system(size: 15))
        case .layout: Text(model.layout == .uk ? "УКР" : "ENG").font(.system(size: 16, weight: .medium))
        case .symbols: Text(!model.symbols ? "#+=" : model.layout == .uk ? "АБВ" : "ABC").font(.system(size: 16, weight: .medium))
        case .shift: Image(systemName: model.shift == .locked ? "capslock.fill" : model.shift == .once ? "shift.fill" : "shift").font(.system(size: 19))
        case .delete: Image(systemName: "delete.left").font(.system(size: 19))
        case .enter: Image(systemName: "return").font(.system(size: 19))
        case .left: Image(systemName: "arrow.left").font(.system(size: 17))
        case .right: Image(systemName: "arrow.right").font(.system(size: 17))
        }
    }
}
