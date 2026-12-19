import AppKit
import SwiftUI

/// A spotlight on the cursor while a finger is on the remote: lighter at the cursor, darker around it.
final class CursorHighlight {
    var enabled = UserDefaults.standard.object(forKey: "cursorHighlight") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "cursorHighlight")
            if !enabled { hide() }
        }
    }

    private var fade: DispatchWorkItem?
    private var shown = false
    private let holder = PanelHolder {
        let p = makeClearPanel(level: .screenSaver)
        p.hasShadow = false
        p.contentView = NSHostingView(rootView: HighlightView())
        p.setContentSize(NSSize(width: HighlightView.size, height: HighlightView.size))
        return p
    }

    /// `point` is in CGEvent coordinates: origin at the top left of the main screen.
    func show(at point: CGPoint) {
        guard enabled, let main = NSScreen.screens.first else { return }
        let half = HighlightView.size / 2
        let panel = shown ? holder.panel : holder.ready()
        panel.setFrameOrigin(NSPoint(x: point.x - half, y: main.frame.maxY - point.y - half))
        if !shown {
            shown = true
            if !panel.isVisible { panel.alphaValue = 0 }
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
        }
        fade?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        fade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    func hide() {
        fade?.cancel()
        fade = nil
        guard shown else { return }
        shown = false
        let panel = holder.panel
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }) { [weak self] in
            if let self, !self.shown { panel.orderOut(nil) }   // a new touch may have come meanwhile
        }
    }
}

struct HighlightView: View {
    static let size = 900.0
    var body: some View {
        // The shade fades out by the edge, so the moving square itself is never visible.
        RadialGradient(stops: [
            .init(color: .white.opacity(0.16), location: 0),
            .init(color: .white.opacity(0.12), location: 0.12),
            .init(color: .white.opacity(0), location: 0.18),
            .init(color: .black.opacity(0), location: 0.18),
            .init(color: .black.opacity(0.34), location: 0.30),
            .init(color: .black.opacity(0.28), location: 0.55),
            .init(color: .black.opacity(0), location: 1),
        ], center: .center, startRadius: 0, endRadius: Self.size / 2)
        .frame(width: Self.size, height: Self.size)
    }
}
