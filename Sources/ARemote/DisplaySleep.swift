import AppKit
import IOKit.ps
import IOKit.pwr_mgt

/// Lets the remote wake the display. ARemote takes the buttons for itself, so macOS never sees them as activity.
/// From real sleep a Bluetooth remote cannot wake a Mac, so the menu can turn off only the display and keep the Mac awake.
final class DisplaySleep {
    private(set) var isAsleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
    private var keepAwake: IOPMAssertionID?

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(slept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(woke), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func slept() { isAsleep = true }

    @objc private func woke() {
        isAsleep = false
        release()
    }

    func wake() {
        var id = IOPMAssertionID(0)
        let status = IOPMAssertionDeclareUserActivity("ARemote: button on the remote" as CFString, kIOPMUserActiveLocal, &id)
        logger.notice("display: wake, status \(status)")
    }

    func turnOff() {
        // On battery the Mac may sleep as usual: an awake one would drain it overnight.
        if IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? == kIOPMACPowerKey, keepAwake == nil {
            var id = IOPMAssertionID(0)
            if IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                           "ARemote: waiting for the remote" as CFString, &id) == kIOReturnSuccess { keepAwake = id }
        }
        logger.notice("display: off, kept awake=\(self.keepAwake != nil)")
        _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
        // Something may keep the display on
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            if let self, !self.isAsleep { self.release() }
        }
    }

    private func release() {
        if let id = keepAwake { IOPMAssertionRelease(id) }
        keepAwake = nil
    }
}
