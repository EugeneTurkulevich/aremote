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
            (panel.contentView as? NSGlassEffectView)?.contentView = nil   // the new panel takes the same content
            panel = make()
        }
        return panel
    }
}

/// A dark floating panel around `content`. It never takes focus or clicks, so the app behind stays active.
func makeOverlay(_ content: NSView) -> NSPanel {
    let p = makeClearPanel(level: .popUpMenu)
    p.appearance = NSAppearance(named: .darkAqua)
    // Over a white page the glass alone is too light for the dimmed texts, and its tintColor does not darken it.
    let shade = NSView()
    shade.wantsLayer = true
    shade.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
    shade.layer?.cornerRadius = 22
    content.frame = shade.bounds   // it may come from a replaced panel with another size
    content.autoresizingMask = [.width, .height]
    shade.addSubview(content)
    p.contentView = makeGlass(shade, cornerRadius: 22)
    return p
}

/// The system Liquid Glass around `content`. It follows the glass and accessibility settings of macOS by itself.
func makeGlass(_ content: NSView, cornerRadius: CGFloat) -> NSGlassEffectView {
    let glass = NSGlassEffectView()
    glass.style = .regular
    glass.cornerRadius = cornerRadius
    glass.contentView = content
    return glass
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
