import AppKit
import ApplicationServices

/// Finds an app's full-screen window and switches to it. Ordinary activation may show another window of the app,
/// and the Accessibility API does not list windows in other Spaces, so this uses the private SkyLight framework.
enum FullScreen {
    struct Window: Equatable { let id: UInt32, space: Int }
    private struct PSN { var high: UInt32 = 0, low: UInt32 = 0 }

    private static let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static func symbol<F>(_ name: String, _: F.Type) -> F? { dlsym(lib, name).map { unsafeBitCast($0, to: F.self) } }

    private static let connection = symbol("CGSMainConnectionID", (@convention(c) () -> Int32).self)?() ?? 0
    private static let copySpaces = symbol("CGSCopyManagedDisplaySpaces", (@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
    private static let windowOwner = symbol("CGSGetWindowOwner", (@convention(c) (Int32, UInt32, UnsafeMutablePointer<Int32>) -> Int32).self)
    private static let ownerPSN = symbol("SLSGetConnectionPSN", (@convention(c) (Int32, UnsafeMutableRawPointer) -> Int32).self)
    private static let setFront = symbol("_SLPSSetFrontProcessWithOptions", (@convention(c) (UnsafeRawPointer, UInt32, UInt32) -> Int32).self)
    private static let postRecord = symbol("SLPSPostEventRecordTo", (@convention(c) (UnsafeRawPointer, UnsafePointer<UInt8>) -> Int32).self)

    private static var displays: [[String: Any]] {
        copySpaces?(connection)?.takeRetainedValue() as? [[String: Any]] ?? []
    }

    /// The newest one when there are several: a video opens its window after the app's main one.
    static func window(of pid: pid_t) -> Window? {
        displays.flatMap { $0["Spaces"] as? [[String: Any]] ?? [] }
            .filter { $0["type"] as? Int == 4 && $0["pid"] as? Int == Int(pid) }
            .compactMap { s in
                guard let id = s["fs_wid"] as? Int, let space = s["ManagedSpaceID"] as? Int else { return nil }
                return Window(id: UInt32(id), space: space)
            }
            .max { $0.id < $1.id }
    }

    static func isVisible(_ w: Window) -> Bool { displays.contains { current($0) == w.space } }

    /// Is the Space in front a full-screen one of this app?
    static func isShowing(_ pid: pid_t) -> Bool {
        displays.contains { d in
            guard let now = current(d) else { return false }
            return (d["Spaces"] as? [[String: Any]] ?? []).contains {
                $0["ManagedSpaceID"] as? Int == now && $0["type"] as? Int == 4 && $0["pid"] as? Int == Int(pid)
            }
        }
    }

    private static func current(_ display: [String: Any]) -> Int? {
        (display["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int
    }

    // MARK: switching

    /// Presses Ctrl+arrow; the argument is true for the right one.
    static var pressArrow: (Bool) -> Void = { _ in }
    private static var attempt = 0   // a newer request cancels the older one

    /// Gives the window focus and makes sure its Space is shown. `done` gets the step that worked, or nil.
    static func show(_ w: Window, pid: pid_t, done: @escaping (String?) -> Void) {
        attempt += 1
        let id = attempt
        let focused = focus(w)
        // Focus alone does not change the Space on macOS 27.3, raising does. The app may need a moment to report its window.
        var raised = false
        wait(id, 0.4, until: { raised = raised || raise(pid); return raised }) { _ in
            wait(id, 0.7, until: { isVisible(w) }) { ok in
                if ok { done("raise"); return }
                _ = raise(pid)   // the first one may have come before the app was active
                wait(id, 0.7, until: { isVisible(w) }) { ok in
                    if ok { done("second raise"); return }
                    walk(id, to: w, left: 20) { ok in
                        if ok, focused { _ = focus(w) }
                        done(ok ? "arrows" : nil)
                    }
                }
            }
        }
    }

    /// Goes one Space at a time, and stops when a key press changes nothing.
    private static func walk(_ id: Int, to w: Window, left: Int, done: @escaping (Bool) -> Void) {
        if isVisible(w) { done(true); return }
        let orders = displays.map { d in (now: current(d), all: (d["Spaces"] as? [[String: Any]] ?? []).compactMap { $0["ManagedSpaceID"] as? Int }) }
        guard left > 0, let d = orders.first(where: { $0.all.contains(w.space) }), let now = d.now,
              let from = d.all.firstIndex(of: now), let to = d.all.firstIndex(of: w.space) else { done(false); return }
        pressArrow(to > from)
        wait(id, 1.5, until: { !displays.contains { current($0) == now } }) { moved in
            moved ? walk(id, to: w, left: left - 1, done: done) : done(false)
        }
    }

    /// False when the window cannot be changed this way.
    static func toggleActiveWindow() -> Bool {
        var on: CFTypeRef?
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, let window = currentWindow(of: pid),
              AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &on) == .success, let on = on as? Bool else { return false }
        return AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, !on as CFBoolean) == .success
    }

    /// Never enters it, unlike the toggle. False when the window cannot be changed this way.
    static func leave() -> Bool {
        var on: CFTypeRef?
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, let window = currentWindow(of: pid),
              AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &on) == .success, let on = on as? Bool else { return false }
        return !on || AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, false as CFBoolean) == .success
    }

    /// Presses the window's own close button: the app may still ask about unsaved work. False when there is none.
    static func closeWindow(of pid: pid_t) -> Bool {
        guard let window = currentWindow(of: pid), let button = element(window, kAXCloseButtonAttribute) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    /// A player's window has no title, the app's main one has its name.
    static func untitledWindowInFocus(of pid: pid_t) -> Bool {
        guard let window = currentWindow(of: pid) else { return false }
        var title: CFTypeRef?
        return AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success && (title as? String)?.isEmpty == true
    }

    /// Closes the window in focus only if it is a player's, and not on the full screen: there Escape leaves it first.
    static func closeUntitledWindow(of pid: pid_t) -> Bool {
        guard untitledWindowInFocus(of: pid), let window = currentWindow(of: pid), !isShowing(pid),
              let button = element(window, kAXCloseButtonAttribute) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    /// The window the app has or would have in focus, in any Space.
    private static func currentWindow(of pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return element(app, kAXFocusedWindowAttribute) ?? element(app, kAXMainWindowAttribute)
    }

    private static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, name as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    /// The app lists only windows of the visible Space, but its main window is reported wherever it is.
    private static func raise(_ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        func value(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
        }
        var candidates = value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
        for name in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] {
            if let v = value(app, name), CFGetTypeID(v) == AXUIElementGetTypeID() { candidates.append(v as! AXUIElement) }
        }
        let full = candidates.filter { value($0, "AXFullScreen") as? Bool == true }
        return full.last.map { AXUIElementPerformAction($0, kAXRaiseAction as CFString) == .success } ?? false
    }

    /// Polls, so each step takes only as long as it needs.
    private static func wait(_ id: Int, _ timeout: Double, until condition: @escaping () -> Bool, then: @escaping (Bool) -> Void) {
        let deadline = Date() + timeout
        func poll() {
            guard id == attempt else { return }
            if condition() { then(true) } else if Date() > deadline { then(false) } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: poll)
            }
        }
        poll()
    }

    /// False when a private call is missing or fails.
    private static func focus(_ w: Window) -> Bool {
        guard let windowOwner, let ownerPSN, let setFront, let postRecord else { return false }
        var owner: Int32 = 0, psn = PSN()
        guard windowOwner(connection, w.id, &owner) == 0, ownerPSN(owner, &psn) == 0,
              setFront(&psn, w.id, 0x200) == 0 else { return false }   // 0x200: as if the user did it
        // Makes it the key window: a synthetic mouse down and up addressed to the window itself.
        var record = [UInt8](repeating: 0, count: 0xF8)
        record[0x04] = 0xF8
        record[0x3A] = 0x10
        for i in 0x20..<0x30 { record[i] = 0xFF }
        withUnsafeBytes(of: w.id) { for (i, b) in $0.enumerated() { record[0x3C + i] = b } }
        for phase: UInt8 in [1, 2] {
            record[0x08] = phase
            _ = postRecord(&psn, record)
        }
        return true
    }
}
