import AppKit

/// Keeps one floating panel and replaces it when macOS has tied it to another Space. That happens to panels of
/// a long-running app in spite of .canJoinAllSpaces, and they would then open where nobody is looking.
final class PanelHolder {
    private let make: () -> NSPanel
    private(set) lazy var panel = make()

    init(_ make: @escaping () -> NSPanel) { self.make = make }

    /// Call right before showing the panel.
    func ready() -> NSPanel {
        if panel.windowNumber > 0, !panel.isOnActiveSpace {
            logger.notice("panel \(self.panel.windowNumber) is stuck in another Space, replacing it")
            panel.orderOut(nil)
            panel = make()
        }
        return panel
    }
}

/// A dark floating panel around `content`. It never takes focus or clicks, so the app behind stays active.
func makeOverlay(_ content: NSView) -> NSPanel {
    let p = makeClearPanel(level: .popUpMenu)
    p.appearance = NSAppearance(named: .darkAqua)
    let back = NSVisualEffectView()
    back.material = .hudWindow
    back.state = .active
    back.wantsLayer = true
    back.layer?.cornerRadius = 22
    back.layer?.masksToBounds = true
    content.frame = back.bounds   // it may come from a replaced panel with another size
    content.autoresizingMask = [.width, .height]
    back.addSubview(content)
    p.contentView = back
    return p
}

func makeClearPanel(level: NSWindow.Level) -> NSPanel {
    let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    p.level = level
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    p.ignoresMouseEvents = true
    p.isOpaque = false
    p.backgroundColor = .clear
    return p
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}

/// The screen with the cursor.
func activeScreen() -> NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }
