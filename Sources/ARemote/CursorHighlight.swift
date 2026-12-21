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
    private var shown = false, isFading = false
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
            isFading = false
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
        isFading = true
        let panel = holder.panel
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }) { [weak self] in
            guard let self, !self.shown else { return }   // a new touch may have come meanwhile
            isFading = false
            panel.orderOut(nil)
        }
    }

    /// Without fading out.
    func hideAtOnce() {
        guard shown || isFading else { return }
        fade?.cancel()
        fade = nil
        (shown, isFading) = (false, false)
        holder.panel.orderOut(nil)
    }
}

struct HighlightView: View {
    static let size = 900.0

    /// Light in the middle, darkest at 45% of the radius, nothing at the edge, so the moving square is never visible.
    private static let stops: [Gradient.Stop] = (0...48).map { i in
        func blend(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t * t * (3 - 2 * t) }   // no visible edges
        let r = Double(i) / 48, darkest = 0.45
        let light = r < darkest ? blend(0.16, -0.32, r / darkest) : blend(-0.32, 0, (r - darkest) / (1 - darkest))
        return .init(color: light > 0 ? .white.opacity(light) : .black.opacity(-light), location: r)
    }

    var body: some View {
        RadialGradient(stops: Self.stops, center: .center, startRadius: 0, endRadius: Self.size / 2)
            .frame(width: Self.size, height: Self.size)
    }
}
