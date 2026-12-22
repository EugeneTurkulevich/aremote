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
    private var place = KeyboardPlace.bottom, isPlacedByHand = false   // by hand: stays there until closed
    private var bottom = NSRect.zero, top = NSRect.zero
    private var watch: Timer?, isAsking = false
    private let queue = DispatchQueue(label: "local.aremote.field")   // a busy app may answer late
    private let host: NSHostingView<KeyboardView>
    private lazy var holder = PanelHolder { [host] in makeOverlay(host) }

    init() {
        host = NSHostingView(rootView: KeyboardView(model: model))
        host.sizingOptions = []
    }

    func open() {
        guard !isOpen else { return }
        isOpen = true
        EscapeKey.start { [weak self] in self?.close() }
        model = KeyboardModel(layout: model.layout)
        let panel = holder.ready()
        if let f = activeScreen()?.visibleFrame {
            let s = KeyboardView.size
            bottom = NSRect(x: f.midX - s.width / 2, y: f.minY + 40, width: s.width, height: s.height)
            top = bottom.offsetBy(dx: 0, dy: f.height - s.height - 80)
            // Before it is shown, so that it does not open over the field and jump.
            place = KeyboardPlace.bottom.avoiding(Self.field()(), bottom: bottom, top: top)
            isPlacedByHand = false
            panel.setFrame(place == .bottom ? bottom : top, display: true)
        }
        show()
        panel.orderFrontRegardless()
        // The field may move while typing: a search page is rebuilt, a new message grows.
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.keepAway() }
        RunLoop.main.add(t, forMode: .common)
        watch = t
    }

    /// Prepared on the main thread, may run on any.
    private static func field() -> () -> CGRect? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, let main = NSScreen.screens.first else { return { nil } }
        let screenTop = main.frame.maxY
        return { FocusedField.place(in: pid, screenTop: screenTop) }
    }

    private func keepAway() {
        guard isOpen, !isPlacedByHand, !isAsking else { return }
        isAsking = true
        let field = Self.field()
        queue.async { [weak self] in
            let found = field()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isAsking = false
                guard self.isOpen, !self.isPlacedByHand else { return }
                self.move(to: self.place.avoiding(found, bottom: self.bottom, top: self.top))
            }
        }
    }

    /// For apps that do not say where the field is.
    func switchPlace() {
        guard isOpen else { return }
        isPlacedByHand = true
        move(to: place.other)
        show()
    }

    private func move(to new: KeyboardPlace) {
        guard new != place else { return }
        place = new
        logger.notice("keyboard: \(new == .top ? "top" : "bottom", privacy: .public), by hand \(self.isPlacedByHand)")
        holder.panel.setFrame(new == .bottom ? bottom : top, display: true)
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        EscapeKey.stop()
        idle?.invalidate()
        watch?.invalidate()
        watch = nil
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
            Text(tr("Play or click: type  ·  Siri: language, hold: move  ·  Menu, TV or Esc: close"))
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
