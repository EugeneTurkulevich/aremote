import AppKit
import SwiftUI

/// A spotlight on the cursor while a finger is on the remote: lighter at the cursor, darker around it.
/// Or, for slides, a bright dot that is always on.
final class CursorHighlight {
    var enabled = UserDefaults.standard.object(forKey: "cursorHighlight") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "cursorHighlight")
            if !enabled { hide() }
        }
    }

    private var fade: DispatchWorkItem?
    private var shown = false, isFading = false
    private let isDot: Bool, size: Double
    private let holder: PanelHolder

    init(dot: Bool = false) {
        isDot = dot
        let size = dot ? DotView.size : HighlightView.size
        self.size = size
        holder = PanelHolder {
            // A slide show may cover even the screen saver's level.
            let p = makeClearPanel(level: dot ? NSWindow.Level(Int(CGShieldingWindowLevel()) + 1) : .screenSaver)
            p.hasShadow = false
            p.contentView = dot ? NSHostingView(rootView: DotView()) : NSHostingView(rootView: HighlightView())
            p.setContentSize(NSSize(width: size, height: size))
            return p
        }
    }

    /// `point` is in CGEvent coordinates: origin at the top left of the main screen.
    func show(at point: CGPoint) {
        guard enabled || isDot, let main = NSScreen.screens.first else { return }
        let half = size / 2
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

struct DotView: View {
    static let size = 90.0

    var body: some View {
        ZStack {
            RadialGradient(colors: [.red.opacity(0.7), .red.opacity(0)], center: .center, startRadius: 8, endRadius: Self.size / 2)
            Circle().fill(.red).stroke(.white, lineWidth: 2).frame(width: 20, height: 20)
        }
        .frame(width: Self.size, height: Self.size)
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
