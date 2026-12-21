import ApplicationServices

/// Tells when another window of one app comes into focus, a new one or one left in front when another closes.
/// Accessibility notifications, no polling.
final class FocusWatch {
    var onChange: () -> Void = {}
    private var observer: AXObserver?
    private var pid: pid_t?

    /// nil stops watching.
    func watch(_ pid: pid_t?) {
        guard pid != self.pid else { return }
        stop()
        guard let pid else { return }
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            Unmanaged<FocusWatch>.fromOpaque(refcon).takeUnretainedValue().onChange()
        }
        var made: AXObserver?
        guard AXObserverCreate(pid, callback, &made) == .success, let made else { return }
        let app = AXUIElementCreateApplication(pid), me = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification] {
            AXObserverAddNotification(made, app, name as CFString, me)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        observer = made
        self.pid = pid
    }

    func stop() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        pid = nil
    }
}
