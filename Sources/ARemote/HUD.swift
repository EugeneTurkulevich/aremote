import AppKit

/// Short on-screen note. Never takes focus or clicks.
final class HUD {
    private let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()
    private var hide: DispatchWorkItem?
    private lazy var holder = PanelHolder { [label, icon] in
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.ignoresMouseEvents = true
        p.isOpaque = false
        p.backgroundColor = .clear
        label.font = .systemFont(ofSize: 24, weight: .medium)
        icon.symbolConfiguration = .init(pointSize: 24, weight: .medium)
        let row = NSStackView(views: [icon, label])
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 16, left: 24, bottom: 16, right: 24)
        row.translatesAutoresizingMaskIntoConstraints = false
        let back = NSVisualEffectView()
        back.material = .hudWindow
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = 18
        back.layer?.masksToBounds = true
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: back.leadingAnchor), row.trailingAnchor.constraint(equalTo: back.trailingAnchor),
            row.topAnchor.constraint(equalTo: back.topAnchor), row.bottomAnchor.constraint(equalTo: back.bottomAnchor),
        ])
        p.contentView = back
        return p
    }

    func show(_ text: String, symbol: String) {
        hide?.cancel()
        let p = holder.ready()
        label.stringValue = text
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        p.setContentSize(p.contentView!.fittingSize)
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let f = screen?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.midX - p.frame.width / 2, y: f.minY + 120)) }
        p.alphaValue = 1
        p.orderFrontRegardless()
        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) {
                if p.alphaValue == 0 { p.orderOut(nil) }
            }
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}
