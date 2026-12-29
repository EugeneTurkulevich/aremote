import AppKit
import Profiles

/// While a full-screen video is in front: no keyboard backlight and no menu bar. Works without the remote.
/// What was changed is kept in the defaults, so it can be put back after a crash too.
final class CinemaMode {
    private static let apps: Set = ["com.apple.TV", "com.colliderli.iina", "io.mpv", "exe:mpv"]
    private static let sites: Set = ["netflix.com", "youtube.com"]
    private static let savedLevel = "cinemaSavedBacklight", menuHidden = "cinemaMenuBarHidden"
    /// Only zero is dark: at 0.001, the lowest level the system itself sets, the keys are still lit.
    private static let off: Float = 0.0005

    private let defaults = UserDefaults.standard
    private var isActive = false
    private var check: Timer?

    var enabled: Bool {
        get { defaults.bool(forKey: "cinemaMode") }
        set {
            defaults.set(newValue, forKey: "cinemaMode")
            update()
        }
    }

    func start() {
        restore()   // left over from a crash
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        update()
    }

    func stop() {
        isActive = false
        check?.invalidate()
        restore()
    }

    @objc private func changed() {
        update()
        // The notification may come before the Space itself has changed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.update() }
    }

    /// Looks at the actual state rather than at events, so a missed one cannot leave the keyboard dark for long.
    private func update() {
        let now = enabled && Self.videoIsInFront()
        guard now != isActive else { return }
        isActive = now
        check?.invalidate()
        if now {
            dim()
            let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.update() }
            RunLoop.main.add(t, forMode: .common)
            check = t
        } else {
            restore()
        }
        logger.notice("cinema: on=\(now) backlight=\(KeyboardBacklight.level ?? -1)")
    }

    private static func videoIsInFront() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication, FullScreen.isShowing(app.processIdentifier) else { return false }
        return apps.contains(app.appID) || app.bundleURL.flatMap(WebApp.site).map(sites.contains) == true
    }

    private func dim() {
        if defaults.object(forKey: Self.savedLevel) == nil, let level = KeyboardBacklight.level, level > Self.off {
            defaults.set(level, forKey: Self.savedLevel)
            KeyboardBacklight.set(0)
        }
        // Web apps from Safari ignore their own setting, so the system-wide one has to change for a while.
        if Self.menuBarShownInFullScreen {
            defaults.set(true, forKey: Self.menuHidden)
            Self.setMenuBarShownInFullScreen(false)
        }
    }

    private func restore() {
        if let level = defaults.object(forKey: Self.savedLevel) as? Float {
            // Turned up by hand meanwhile: leave it so.
            if let now = KeyboardBacklight.level, now <= Self.off { KeyboardBacklight.set(level) }
            defaults.removeObject(forKey: Self.savedLevel)
        }
        if defaults.bool(forKey: Self.menuHidden) {
            Self.setMenuBarShownInFullScreen(true)
            defaults.removeObject(forKey: Self.menuHidden)
        }
    }

    // MARK: menu bar

    private static let key = "AppleMenuBarVisibleInFullscreen" as CFString

    private static var menuBarShownInFullScreen: Bool {
        CFPreferencesCopyValue(key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Bool ?? false
    }

    private static func setMenuBarShownInFullScreen(_ on: Bool) {
        CFPreferencesSetValue(key, on as CFBoolean, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        DistributedNotificationCenter.default().postNotificationName(
            .init("AppleInterfaceFullScreenMenuBarVisibilityChangedNotification"), object: nil, userInfo: nil, deliverImmediately: true)
    }
}
