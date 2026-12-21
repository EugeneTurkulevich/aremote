import AppKit
import ApplicationServices
import PointerEngine

/// Enlarges file dialogs and menus, which are too small to read from a sofa, or the whole screen when asked.
/// Only while the remote is in use: at the desk nothing changes.
final class ScreenZoom {
    private static let leftOn = "zoomLeftOn"
    private static let everythingHold: TimeInterval = 15

    /// True while the remote moves the cursor; the whole screen is enlarged only then.
    var isTrackpad: () -> Bool = { true }

    /// Enlarge everything, not only dialogs and menus.
    var everything = UserDefaults.standard.bool(forKey: "zoomEverything") {
        didSet { UserDefaults.standard.set(everything, forKey: "zoomEverything") }
    }

    /// Posts the cursor again at the place where it already is.
    var repeatPosition: () -> Void = {}

    /// True while ARemote shows something of its own.
    var isSuspended: () -> Bool = { false }

    static let levels = [1.25, 1.5, 1.75, 2, 2.5]

    /// How much to enlarge; 0 turns it off.
    var level = UserDefaults.standard.object(forKey: "zoomLevel") as? Double ?? 1.5 {
        didSet {
            UserDefaults.standard.set(level, forKey: "zoomLevel")
            if level == 0 { stop() } else if isOn { goal = level }
        }
    }

    private var lastUse = Date.distantPast
    private var watch: Timer?, animation: Timer?
    private var isOn = false, misses = 0, hovers = 0
    private var factor = 1.0, goal = 1.0
    private var screen = CGRect.zero
    private var cursor = CGPoint.zero
    private var changedAt = Date.distantPast   // by us, not by a mouse

    func start() {
        // Left over from a crash
        if UserDefaults.standard.bool(forKey: Self.leftOn) { reset() }
    }

    /// The Mac's own keyboard or trackpad is in use now: no zoom until the remote is used again.
    func remoteLeft() {
        lastUse = .distantPast
        guard isOn || animation != nil else { return }   // called for every move of a mouse
        logger.notice("zoom: off, the Mac itself is in use")
        stop()
    }

    /// Ends the zoom at once.
    func stop() {
        watch?.invalidate()
        watch = nil
        if factor != 1 {
            reset()
            repeatPosition()   // before the animation goes: until then we know where the cursor is
        }
        animation?.invalidate()
        animation = nil
        isOn = false
        goal = 1
    }

    private func reset() {
        screen = CGDisplayBounds(CGMainDisplayID())
        factor = 1
        apply()
    }

    /// Looks for something to enlarge during the next minute.
    func remoteUsed() {
        lastUse = Date()
        guard level > 0, watch == nil else { return }
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.look() }
        RunLoop.main.add(t, forMode: .common)
        watch = t
    }

    private func look() {
        guard isOn || Date().timeIntervalSince(lastUse) < 60 else {
            watch?.invalidate()
            watch = nil
            return
        }
        if !isSuspended(), hasTarget() {
            misses = 0
            if !isOn { zoomIn() }
        } else if isOn {
            misses += 1   // moving along the menu bar closes one menu before the next one opens
            if misses >= 2 || isSuspended() { zoomOut() }
        }
    }

    private func zoomIn() {
        if animation == nil {
            cursor = CGEvent(source: nil)?.location ?? .zero
            var display = CGMainDisplayID(), count: UInt32 = 0
            CGGetDisplaysWithPoint(cursor, 1, &display, &count)
            screen = CGDisplayBounds(display)
        }
        // Somebody already uses the zoom of macOS: leave it alone.
        guard factor != 1 || Self.systemFactor() < 1.001 else { return }
        isOn = true
        goal = level
        UserDefaults.standard.set(true, forKey: Self.leftOn)
        logger.notice("zoom: on factor=\(self.level)")
        animate()
    }

    private func zoomOut() {
        isOn = false
        goal = 1
        logger.notice("zoom: off")
        animate()
    }

    private func animate() {
        guard animation == nil else { return }
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        animation = t
    }

    private func tick() {
        if factor != goal {
            factor += (goal - factor) * 0.22
            if abs(goal - factor) < 0.004 { factor = goal }
            changedAt = Date()
            apply()
            repeatPosition()
            return
        }
        let reading = CGEvent(source: nil)?.location ?? cursor
        let isOff = hypot(reading.x - cursor.x, reading.y - cursor.y) > 1.5
        if Date().timeIntervalSince(changedAt) < 0.15 {
            if isOff { repeatPosition() }   // macOS shifts the picture a little later than we ask
        } else if factor == 1 {
            animation?.invalidate()
            animation = nil
        } else if isOff {
            cursor = onScreen(reading)   // moved with a mouse or the Mac's own trackpad
            apply()
        }
    }

    /// The cursor while zoomed in; asking macOS right after a change may give an old place.
    var position: CGPoint? { animation == nil ? nil : cursor }

    /// Call before moving the cursor: the picture moves along.
    func cursorWillMove(to point: CGPoint) {
        guard animation != nil else { return }
        let isNew = point != cursor
        cursor = onScreen(point)
        guard isNew, factor != 1 else { return }
        changedAt = Date()
        apply()
    }

    private func onScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, screen.minX), screen.maxX), y: min(max(p.y, screen.minY), screen.maxY))
    }

    // MARK: what to enlarge

    private func hasTarget() -> Bool {
        // Left alone for a while: let go, a video may be playing.
        if everything, isTrackpad(), Date().timeIntervalSince(lastUse) < Self.everythingHold { return true }
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        if Self.hasOpenMenu(app.processIdentifier) || isOnMenuBar() { return true }
        return Self.hasFileDialog(app.processIdentifier)
    }

    /// The cursor rests on the menu bar: enlarge before a menu opens, so its titles can be read too.
    private func isOnMenuBar() -> Bool {
        let point = position ?? CGEvent(source: nil)?.location ?? .zero
        var display = CGMainDisplayID(), count: UInt32 = 0
        CGGetDisplaysWithPoint(point, 1, &display, &count)
        hovers = point.y - CGDisplayBounds(display).minY < 30 ? hovers + 1 : 0
        return hovers >= 2   // not when just passing by
    }

    /// Small windows in the same layer are tooltips.
    private static func hasOpenMenu(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { w in
            guard w[kCGWindowOwnerPID as String] as? Int == Int(pid), w[kCGWindowLayer as String] as? Int == 101,
                  let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
            return b.width >= 80 && b.height >= 60
        }
    }

    /// An open or save dialog, on its own or attached to a window.
    private static func hasFileDialog(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        func value(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
        }
        func isDialog(_ e: AXUIElement) -> Bool { ["open-panel", "save-panel"].contains(value(e, kAXIdentifierAttribute) as? String ?? "") }
        guard let v = value(app, kAXFocusedWindowAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return false }
        let window = v as! AXUIElement
        return isDialog(window) || (value(window, kAXChildrenAttribute) as? [AXUIElement] ?? []).contains {
            value($0, kAXRoleAttribute) as? String == kAXSheetRole && isDialog($0)
        }
    }

    // MARK: system zoom, private SkyLight calls

    private static let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static func symbol<F>(_ name: String, _: F.Type) -> F? { dlsym(lib, name).map { unsafeBitCast($0, to: F.self) } }
    private static let connection = symbol("CGSMainConnectionID", (@convention(c) () -> Int32).self)?() ?? 0
    private static let setter = symbol("CGSSetZoomParameters", (@convention(c) (Int32, UnsafePointer<CGPoint>, Double, Bool) -> Int32).self)
    private static let getter = symbol("CGSGetZoomParameters", (@convention(c) (Int32, UnsafeMutablePointer<CGPoint>, UnsafeMutablePointer<Double>, UnsafeMutablePointer<Bool>) -> Int32).self)

    private static func systemFactor() -> Double {
        var p = CGPoint.zero, f = 1.0, smooth = false
        return getter?(connection, &p, &f, &smooth) == 0 ? f : 1
    }

    private func apply() {
        var c = ZoomGeometry.center(cursor: cursor, factor: factor, screen: screen)
        if let status = Self.setter?(Self.connection, &c, factor, true), status != 0 { logger.error("zoom: status \(status)") }
        if factor == 1 { UserDefaults.standard.removeObject(forKey: Self.leftOn) }
    }
}
