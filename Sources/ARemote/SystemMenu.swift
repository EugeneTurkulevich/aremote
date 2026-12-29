import AppKit
import ApplicationServices
import MenuModel
import Profiles

/// Contents of the on-screen menu.
final class SystemMenu {
    var perform: (Action, String) -> Void = { _, _ in }   // action, target app
    var keyboard: () -> Void = {}
    var airMouse: () -> Bool = { false }
    var toggleAirMouse: () -> Void = {}
    var tiltGestures: () -> Bool = { false }
    var toggleTiltGestures: () -> Void = {}
    var notify: (String) -> Void = { _ in }
    var turnDisplayOff: () -> Void = {}
    var recentApps: () -> [String] = { [] }               // appIDs, the active app first

    private var webApps: [String: URL] = [:]              // site -> app

    init() { findWebApps() }

    private func findWebApps() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let found = WebApp.installed()
            DispatchQueue.main.async { self?.webApps = found }
        }
    }

    func root() -> [MenuItem] {
        findWebApps()   // for the next time: apps come and go
        var items = [MenuItem(tr("Media"), .symbol("play.tv"), .open(media)),
                     MenuItem(tr("Apps"), .symbol("square.grid.2x2"), .open(switchApps)),
                     MenuItem(tr("Keyboard"), .symbol("keyboard"), .run(keyboard)),
                     MenuItem(tr("Air mouse"), .symbol("gyroscope"), checked: airMouse(), .update { [unowned self] in toggleAirMouse() }),
                     MenuItem(tr("Tilt gestures"), .symbol("dial.medium"), checked: tiltGestures(), .update { [unowned self] in toggleTiltGestures() })]
        for app in runningApps() where ["com.spotify.client", "com.apple.Music"].contains(app.bundleIdentifier) {
            items.append(MenuItem(tr("%@: pause and tracks", name(app)), icon(app), .open { [unowned self] in player(app.bundleIdentifier!) }))
        }
        let volume = AudioOutput.volume.map { AudioOutput.muted == true ? tr("muted") : "\(Int(($0 * 100).rounded()))%" }
        // Last, so that one swipe up from the top reaches it.
        let close = activeApp().map { a in [MenuItem(tr("Close window: %@", name(a)), .symbol("xmark.circle"), .run { [unowned self] in closeWindow(a) })] } ?? []
        return items + [
            MenuItem(tr("Sound"), .symbol("speaker.wave.2"), detail: volume,
                     adjust: volume == nil ? nil : AudioOutput.changeVolume, .open(sound)),
        ] + brightness() + [
            MenuItem(tr("Files"), .symbol("folder"), .open(places)),
            MenuItem(tr("Sleep and lock"), .symbol("moon"), .open(power)),
        ] + close
    }

    private func activeApp() -> NSRunningApplication? {
        guard let a = NSWorkspace.shared.frontmostApplication, a.activationPolicy == .regular else { return nil }
        return a
    }

    private func closeWindow(_ app: NSRunningApplication) {
        let closed = FullScreen.closeWindow(of: app.processIdentifier)
        logger.notice("close window of \(app.bundleIdentifier ?? "?", privacy: .public) -> \(closed)")
        if !closed { notify(tr("%@: no window to close", name(app))) }
    }

    // MARK: media

    /// Apps that are not installed are left out.
    private func media() -> [MenuItem] {
        let apps: [(String, URL?)] = [
            ("Spotify", installed("com.spotify.client")), ("Apple TV", installed("com.apple.TV")),
            ("Netflix", webApps["netflix.com"]), ("YouTube", webApps["youtube.com"]),
            ("Google Photos", webApps["photos.google.com"]),
            ("IINA", installed("com.colliderli.iina")),
        ]
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path })
        return apps.compactMap { title, url in
            url.map { u in
                MenuItem(title, .file(u.path), detail: running.contains(u.standardizedFileURL.path) ? tr("open") : nil, .run { launch(u) })
            }
        } + mpv()
    }

    /// Without a bundle it is neither found nor opened the way apps are.
    private func mpv() -> [MenuItem] {
        let running = NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular && ["exe:mpv", "io.mpv"].contains($0.appID) }
        let program = ["/opt/homebrew/bin/mpv", "/usr/local/bin/mpv"].first(where: FileManager.default.isExecutableFile)
        let bundle = installed("io.mpv")
        guard running != nil || bundle != nil || program != nil else { return [] }
        return [MenuItem("mpv", bundle.map { .file($0.path) } ?? .symbol("play.rectangle"), detail: running == nil ? nil : tr("open"), .run {
            if let running { bringForward(running) }
            else if let bundle { launch(bundle) }
            else if let program { start(program) }
        })]
    }

    private func installed(_ id: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }

    // MARK: apps

    private func runningApps() -> [NSRunningApplication] {
        let recent = recentApps()
        func rank(_ a: NSRunningApplication) -> Int { recent.firstIndex(of: a.appID) ?? .max }
        return NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            .sorted { (rank($0), name($0)) < (rank($1), name($1)) }
    }

    private func name(_ a: NSRunningApplication) -> String { a.localizedName ?? a.bundleIdentifier ?? "?" }
    private func icon(_ a: NSRunningApplication) -> MenuItem.Icon { a.bundleURL.map { .file($0.path) } ?? .symbol("app") }

    private func switchApps() -> [MenuItem] {
        var apps = runningApps()
        // The active app goes last, so the previous one is a single click away.
        if let first = apps.first, first.appID == recentApps().first { apps.append(apps.removeFirst()) }
        return apps.map { a in MenuItem(name(a), icon(a), .run { bringForward(a) }) } + [
            MenuItem(tr("Close window"), .symbol("xmark.app"), .open { [unowned self] in
                runningApps().map { a in MenuItem(name(a), icon(a), .run { [unowned self] in closeWindow(a) }) }
            }),
        ]
    }

    private func player(_ app: String) -> [MenuItem] {
        [(tr("Play / pause"), "playpause", .playPause), (tr("Next"), "forward", .next), (tr("Previous"), "backward", .previous)]
            .map { (title: String, symbol: String, key: Action.MediaKey) in
                MenuItem(title, .symbol(symbol), .update { [unowned self] in perform(.player(key), app) })
            }
    }

    /// For the display the menu is on. Left out when that one cannot be controlled.
    private func brightness() -> [MenuItem] {
        guard let display = activeScreen()?.displayID, let value = Brightness.value(of: display) else { return [] }
        return [MenuItem(tr("Brightness"), .symbol("sun.max"), detail: "\(Int((value * 100).rounded()))%",
                         adjust: { Brightness.change(of: display, by: $0) }, .none)]
    }

    // MARK: sound

    private func sound() -> [MenuItem] {
        let current = AudioOutput.current
        let mute = AudioOutput.muted.map { on in
            [MenuItem(tr("Mute"), .symbol("speaker.slash"), checked: on, .update { AudioOutput.setMuted(!on) })]
        } ?? []
        return AudioOutput.devices.map { d in
            MenuItem(d.name, .symbol("hifispeaker"), checked: d.id == current, .update { AudioOutput.select(d.id) })
        } + mute
    }

    // MARK: files

    private func places() -> [MenuItem] {
        let fm = FileManager.default
        let dirs: [(String, String, FileManager.SearchPathDirectory)] = [
            (tr("Movies"), "film", .moviesDirectory), (tr("Downloads"), "arrow.down.circle", .downloadsDirectory),
            (tr("Desktop"), "menubar.dock.rectangle", .desktopDirectory), (tr("Documents"), "doc", .documentDirectory),
            (tr("Music"), "music.note", .musicDirectory), (tr("Pictures"), "photo", .picturesDirectory),
        ]
        return dirs.compactMap { title, symbol, dir in
            fm.urls(for: dir, in: .userDomainMask).first.map { url in MenuItem(title, .symbol(symbol), .load { list(url) }) }
        } + [
            MenuItem(tr("Home folder"), .symbol("house"), .load { list(fm.homeDirectoryForCurrentUser) }),
            MenuItem(tr("Disks"), .symbol("externaldrive"), .load { list(URL(fileURLWithPath: "/Volumes")) }),
        ]
    }

    // MARK: power

    private func power() -> [MenuItem] {
        // The pause lets the button release arrive first: it could wake the display again.
        func later(_ action: @escaping () -> Void) -> () -> Void {
            { DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: action) }
        }
        return [
            MenuItem(tr("Turn the display off"), .symbol("display"), detail: tr("the remote wakes it"), .run(later(turnDisplayOff))),
            MenuItem(tr("Lock"), .symbol("lock"), .run { [unowned self] in perform(Action("key:ctrl+cmd+q")!, "") }),
            MenuItem(tr("Put the Mac to sleep"), .symbol("moon.zzz"), detail: tr("the keyboard wakes it"), .run(later {
                _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["sleepnow"])
            })),
        ]
    }
}

extension NSRunningApplication {
    /// The bundle ID, or "exe:name" for a program that has none.
    var appID: String { bundleIdentifier ?? "exe:" + (executableURL?.lastPathComponent ?? "") }
}

/// A running app, with or without a bundle: its full-screen window first, if there is one.
func bringForward(_ app: NSRunningApplication) {
    if app.bundleIdentifier != nil, let url = app.bundleURL { launch(url); return }
    func front() {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, true as CFBoolean)
    }
    if !showFullScreen(app, orElse: front) { front() }
}

/// A program with a window of its own, run without a terminal.
private func start(_ program: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: program)
    process.arguments = ["--player-operation-mode=pseudo-gui"]   // a window that waits for a file
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    // mpv looks for yt-dlp there, and an app started by macOS does not.
    var environment = ProcessInfo.processInfo.environment
    environment["PATH"] = (program as NSString).deletingLastPathComponent + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
    process.environment = environment
    do { try process.run() } catch { logger.error("start \(program, privacy: .public): \(error.localizedDescription, privacy: .public)") }
}

/// Opens the app, or brings it forward when it runs: its full-screen window first, if there is one.
func launch(_ url: URL) {
    let path = url.standardizedFileURL.path
    let app = NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL.path == path }
    guard let app, showFullScreen(app, orElse: { open(url) }) else { open(url); return }
}

/// False when the app has no full-screen window. `orElse` runs when there is one, but it could not be shown.
@discardableResult func showFullScreen(_ app: NSRunningApplication, orElse: @escaping () -> Void = {}) -> Bool {
    guard let window = FullScreen.window(of: app.processIdentifier) else { return false }
    let start = Date()
    FullScreen.show(window, pid: app.processIdentifier) { step in
        logger.notice("full screen \(app.bundleIdentifier ?? "?", privacy: .public) window=\(window.id) by=\(step ?? "FAILED", privacy: .public) ms=\(Int(Date().timeIntervalSince(start) * 1000))")
        if step == nil { orElse() }
    }
    return true
}

/// Launch Services also brings a running app forward; a background app may not do that with activate().
private func open(_ url: URL) {
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
        if let error { logger.error("open app: \(error.localizedDescription, privacy: .public)") }
    }
}

private func contents(_ dir: URL) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                options: .skipsHiddenFiles)
}

private func isFolder(_ url: URL) -> Bool {
    let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    return v?.isDirectory == true && v?.isPackage != true
}

private func byName(_ a: URL, _ b: URL) -> Bool { a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending }

private func list(_ dir: URL) -> [MenuItem] {
    let finder = MenuItem(tr("Open in Finder"), .symbol("macwindow"), .run { NSWorkspace.shared.open(dir) })
    do {
        let all = try contents(dir).map { (url: $0, folder: isFolder($0)) }
            .sorted { $0.folder != $1.folder ? $0.folder : byName($0.url, $1.url) }
        return all.map { url, folder in
            MenuItem(FileManager.default.displayName(atPath: url.path), .file(url.path),
                     folder ? .load { list(url) } : .run { NSWorkspace.shared.open(url) })
        } + [finder]
    } catch {
        return [MenuItem(tr("No access to the folder"), .symbol("exclamationmark.triangle"), detail: error.localizedDescription, .none), finder]
    }
}
