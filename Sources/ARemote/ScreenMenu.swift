import AppKit
import MenuModel
import SwiftUI

/// The on-screen menu window. It never takes focus, so the app behind stays active.
final class ScreenMenu {
    enum Input { case up, down, left, right, enter, back }

    var build: () -> [MenuItem] = { [] }
    /// What the buttons do, drawn beside the menu when the screen has room.
    var help: () -> RemoteHelp? = { nil }
    var onClose: () -> Void = {}
    private(set) var isOpen = false

    private var nav: MenuNavigator?
    private var idle: Timer?
    private let host = NSHostingView(rootView: MenuView(nav: nil))
    private lazy var holder = PanelHolder { [host] in
        host.sizingOptions = []
        return makeOverlay(host)
    }
    private let helpHost = NSHostingView(rootView: AnyView(EmptyView()))
    private lazy var helpHolder = PanelHolder { [helpHost] in
        helpHost.sizingOptions = []
        return makeOverlay(helpHost)
    }

    func toggle() { isOpen ? close() : open() }

    func open() {
        guard !isOpen else { return }
        isOpen = true
        EscapeKey.start { [weak self] in self?.close() }
        nav = MenuNavigator(title: "ARemote", build)
        let panel = holder.ready()
        _ = helpHolder.ready()
        show()
        panel.orderFrontRegardless()
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        EscapeKey.stop()
        idle?.invalidate()
        nav = nil
        holder.panel.orderOut(nil)
        helpHolder.panel.orderOut(nil)
        onClose()
    }

    func handle(_ input: Input) {
        guard isOpen else { return }
        if input == .left || input == .right {
            if nav?.adjust(input == .right ? 1 : -1) == true { show() } else { handle(input == .right ? .enter : .back) }
            return
        }
        switch input {
        case .up: nav?.move(-1)
        case .down: nav?.move(1)
        case .left, .right: break   // handled above
        case .back:
            if nav?.back() != true { close(); return }
        case .enter:
            switch nav?.select() {
            case let .close(action):
                close()
                action()
                return
            case let .load(page, build):
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let items = build()
                    DispatchQueue.main.async {
                        guard let self, self.isOpen else { return }
                        self.nav?.fill(page: page, items)
                        self.show()
                    }
                }
            case .stay, nil: break
            }
        }
        show()
    }

    private func show() {
        guard let nav else { return }
        host.rootView = MenuView(nav: nav)
        let size = MenuView.size(nav)
        if let f = activeScreen()?.visibleFrame {
            // With the picture the menu moves to the left, and the picture takes the rest of the width.
            let margin = 40.0, gap = 24.0
            let helpWidth = f.width - 2 * margin - gap - size.width
            let help = helpWidth >= 760 ? help() : nil   // narrower, the labels no longer fit beside the picture
            let x = help == nil ? f.midX - size.width / 2 : f.minX + margin
            holder.panel.setFrame(NSRect(x: x, y: f.midY - size.height / 2, width: size.width, height: size.height), display: true)
            if let help {
                let height = min(f.height - 2 * margin, 900)
                helpHost.rootView = AnyView(RemoteHelpView(help: help.fitted(to: helpWidth)))
                helpHolder.panel.setFrame(NSRect(x: x + size.width + gap, y: f.midY - height / 2, width: helpWidth, height: height), display: true)
                helpHolder.panel.orderFrontRegardless()
            } else {
                helpHolder.panel.orderOut(nil)
            }
        }
        idle?.invalidate()
        let t = Timer(timeInterval: 45, repeats: false) { [weak self] _ in self?.close() }
        RunLoop.main.add(t, forMode: .common)
        idle = t
    }
}

struct MenuView: View {
    static let rows = 12, rowHeight = 50.0, header = 62.0, footer = 44.0, width = 600.0
    let nav: MenuNavigator?

    static func size(_ nav: MenuNavigator) -> CGSize {
        CGSize(width: width, height: header + footer + rowHeight * Double(max(2, min(rows, nav.page.items.count))))
    }

    var body: some View {
        if let nav {
            VStack(spacing: 0) {
                HStack {
                    Text(nav.page.title).font(.system(size: 24, weight: .semibold)).lineLimit(1)
                    Spacer()
                    if nav.page.items.count > Self.rows {
                        Text("\(nav.page.selection + 1) / \(nav.page.items.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 28).frame(height: Self.header)
                if nav.page.items.isEmpty {
                    Text(nav.page.loading ? tr("Loading… If macOS asks for permission, close the menu with TV and answer.") : tr("Empty"))
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 28).frame(maxHeight: .infinity)
                } else {
                    ForEach(Array(nav.visible(Self.rows)), id: \.self) { row(nav.page.items[$0], selected: $0 == nav.page.selection) }
                    Spacer(minLength: 0)
                }
                Text(tr("Play or click: select  ·  Menu: back  ·  TV or Esc: close"))
                    .font(.system(size: 13)).foregroundStyle(.secondary).frame(height: Self.footer)
            }
            .frame(width: Self.width, height: Self.size(nav).height)
        }
    }

    private func row(_ item: MenuItem, selected: Bool) -> some View {
        HStack(spacing: 14) {
            icon(item.icon).frame(width: 30, height: 30)
            Text(item.title).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            if let detail = item.detail { Text(detail).font(.system(size: 15)).lineLimit(1).opacity(0.7) }
            if item.checked { Image(systemName: "checkmark") }
            if item.adjust != nil { Image(systemName: "chevron.left.chevron.right").font(.system(size: 14, weight: .semibold)).opacity(0.5) }
            switch item.effect {
            case .open, .load: Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).opacity(0.5)
            default: EmptyView()
            }
        }
        .font(.system(size: 20))
        .foregroundStyle(selected ? Color.white : Color.primary)
        .padding(.horizontal, 14).frame(height: Self.rowHeight)
        .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor : .clear))
        .padding(.horizontal, 14)
    }

    @ViewBuilder private func icon(_ icon: MenuItem.Icon) -> some View {
        switch icon {
        case let .symbol(name): Image(systemName: name)
        case let .file(path): Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
        }
    }
}
