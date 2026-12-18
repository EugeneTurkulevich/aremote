import AppKit

enum MissionControl {
    static func open() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
    }

    /// There is no API for this, and on macOS 27.3 the Dock no longer announces it. While Mission Control is open,
    /// WindowManager shows display-wide windows above ordinary ones: the Spaces bar (layer 14) and an overlay (19).
    static var isOpen: Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let widths = NSScreen.screens.map(\.frame.width)
        return windows.contains { w in
            guard w[kCGWindowOwnerName as String] as? String == "WindowManager",
                  let layer = w[kCGWindowLayer as String] as? Int, (10...20).contains(layer),
                  let bounds = w[kCGWindowBounds as String] as? [String: Double], let width = bounds["Width"] else { return false }
            return widths.contains { abs($0 - width) < 1 }
        }
    }
}
