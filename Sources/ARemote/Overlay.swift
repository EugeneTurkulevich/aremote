import AppKit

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

/// The screen with the cursor.
func activeScreen() -> NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }
