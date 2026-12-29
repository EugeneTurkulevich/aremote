public struct Profile: Codable {
    public enum Mode: String, Codable { case trackpad, remote }
    public enum Input: String, CaseIterable {
        case up, down, left, right, select, menu, playPause, fullScreen
        case selectLeft, selectRight   // a click at the left or right quarter of the touchpad

        /// What an input does when no profile names it, the default one included.
        var standIn: Input? { self == .selectLeft || self == .selectRight ? .select : nil }
    }

    public let name: String                // built-in names are also translation keys
    /// Set for built-in profiles and their copies in the user's file. Raise it with every change of a built-in one.
    public let version: Int?
    public let apps: [String]              // bundle IDs, "exe:mpv" for programs without one, or "site:netflix.com" for web apps
    public let mode: Mode                  // chosen when the app comes to the front
    public let fullScreenMode: Mode?       // while its full-screen window is in front; nil: the same as `mode`
    public let playerWindowMode: Mode?     // while a window without a title is in front, as Apple TV plays a film in
    /// In remote mode, swipes left and right count anywhere on the touchpad and at once, one step for each touch,
    /// and a light tap at the edges does the same as a click there:
    /// for turning pages or photos, where a stray one does no harm. nil: as in players, from the top edge after a rest.
    public let freeSwipes: Bool?
    /// In remote mode with the air mouse on, a resting finger shows a bright dot that the turning remote moves: for slides.
    public let pointer: Bool?
    public let actions: [String: Action]   // Input name -> action; anything missing uses the fallback
    /// Only in that mode, before `actions`.
    public let trackpadActions: [String: Action]?, remoteActions: [String: Action]?

    func actions(in mode: Mode) -> [String: Action] { (mode == .trackpad ? trackpadActions : remoteActions) ?? [:] }

    /// The app's own profile first, then the default one; in each, what is set for the mode comes before the rest.
    /// So the default one may let Play control the music in trackpad mode, while a video site keeps its own play key.
    public func action(_ input: Input, in mode: Mode) -> Action {
        let key = input.rawValue
        return actions(in: mode)[key] ?? actions[key] ?? Self.fallback.actions(in: mode)[key] ?? Self.fallback.actions[key]
            ?? input.standIn.map { action($0, in: mode) } ?? .none
    }

    /// Whether tilting the remote may repeat left and right in remote mode: only where they are plain keys, as for seeking.
    /// Not where they turn pages or change tracks: a tilt would skip many.
    public var canTiltSeek: Bool {
        guard freeSwipes != true, pointer != true else { return false }
        return [Input.left, .right].allSatisfy { if case .key = action($0) { true } else { false } }
    }

    /// In remote mode, where the profile's actions matter most.
    public func action(_ input: Input) -> Action { action(input, in: .remote) }

    init(name: String, version: Int?, apps: [String], mode: Mode, fullScreenMode: Mode? = nil, playerWindowMode: Mode? = nil,
         freeSwipes: Bool? = nil, pointer: Bool? = nil, actions: [String: Action], trackpadActions: [String: Action]? = nil, remoteActions: [String: Action]? = nil) {
        self.name = name
        self.version = version
        self.apps = apps
        self.mode = mode
        self.fullScreenMode = fullScreenMode
        self.playerWindowMode = playerWindowMode
        self.freeSwipes = freeSwipes
        self.pointer = pointer
        self.actions = actions
        self.trackpadActions = trackpadActions
        self.remoteActions = remoteActions
    }

    private init(_ name: String, v version: Int? = nil, _ apps: [String], _ mode: Mode, fullScreen: Mode? = nil, player: Mode? = nil,
                 freeSwipes: Bool? = nil, pointer: Bool? = nil, _ actions: [Input: String], trackpad: [Input: String]? = nil, remote: [Input: String]? = nil) {
        func parse(_ a: [Input: String]) -> [String: Action] { Dictionary(uniqueKeysWithValues: a.map { ($0.rawValue, Action($1)!) }) }
        self.init(name: name, version: version, apps: apps, mode: mode, fullScreenMode: fullScreen, playerWindowMode: player,
                  freeSwipes: freeSwipes, pointer: pointer, actions: parse(actions), trackpadActions: trackpad.map(parse), remoteActions: remote.map(parse))
    }

    /// Every input the profile names, in any mode: for checking the user's file.
    var inputNames: [String] { Array(actions.keys) + (trackpadActions?.keys.map { $0 } ?? []) + (remoteActions?.keys.map { $0 } ?? []) }

    /// The full screen first: a player's window may be on it too.
    public func mode(fullScreen: Bool, playerWindow: Bool = false) -> Mode {
        fullScreen ? fullScreenMode ?? mode : playerWindow ? playerWindowMode ?? mode : mode
    }

    /// Versions are not compared.
    func hasSameContent(as other: Profile) -> Bool {
        name == other.name && Set(apps) == Set(other.apps) && mode == other.mode && fullScreenMode == other.fullScreenMode
            && playerWindowMode == other.playerWindowMode && (freeSwipes ?? false) == (other.freeSwipes ?? false)
            && (pointer ?? false) == (other.pointer ?? false)
            && actions == other.actions && (trackpadActions ?? [:]) == (other.trackpadActions ?? [:])
            && (remoteActions ?? [:]) == (other.remoteActions ?? [:])
    }

    /// In trackpad mode Play is for the music in the background, and confirms, like Return, when there is none:
    /// a video site or a presentation names its own play key.
    public static let fallback = Profile("Default", [], .trackpad, [
        .up: "key:up", .down: "key:down", .left: "key:left", .right: "key:right",
        .select: "key:return", .menu: "key:escape", .playPause: "media:playPause",
        .fullScreen: "fullscreen",
    ], trackpad: [.playPause: "music"])

    public static let builtIn = [
        // A click at the edges: the media keys, which go back to the start first, like the keys of the keyboard.
        // Video: the cursor in a window, to pick a file or an episode; the remote while it plays on the whole screen.
        // Players with the cursor: Play clicks, to pick an episode or a playlist without moving the thumb to the touchpad.
        Profile("Video", v: 5, ["com.colliderli.iina", "com.apple.QuickTimePlayerX"], .trackpad, fullScreen: .remote,
                [.select: "key:space", .playPause: "key:space", .selectLeft: "media:previous", .selectRight: "media:next"],
                trackpad: [.playPause: "click"]),
        // Like Video, but a film plays in a window of its own, without a title: the remote there too, and Menu closes
        // that window, not the library, which brings the cursor back.
        Profile("Apple TV", v: 3, ["com.apple.TV"], .trackpad, fullScreen: .remote, player: .remote,
                [.select: "key:space", .playPause: "key:space", .selectLeft: "media:previous", .selectRight: "media:next",
                 .menu: "closeplayer"],
                trackpad: [.playPause: "click"]),
        Profile("Music", v: 3, ["com.apple.Music", "com.spotify.client"], .remote,
                [.left: "player:previous", .right: "player:next", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "player:playPause", .playPause: "player:playPause", .selectLeft: "media:previous", .selectRight: "media:next"],
                trackpad: [.playPause: "click"]),
        // Homebrew installs mpv as a bare program, without a bundle ID. It has no library to click in, so Play is Space
        // in a window too. Its up and down keys jump a whole minute: the swipes are for the volume.
        Profile("mpv", v: 1, ["exe:mpv", "io.mpv"], .trackpad, fullScreen: .remote,
                [.up: "media:volumeUp", .down: "media:volumeDown", .select: "key:space", .playPause: "key:space",
                 .selectLeft: "media:previous", .selectRight: "media:next"]),
        // Web apps. They cannot be scripted, so use the sites' own shortcuts.
        // Video sites: in a window Menu goes back, like in the browser; on the full screen it stays Escape, which leaves it.
        Profile("YouTube", v: 4, ["site:youtube.com"], .trackpad, fullScreen: .remote,
                [.select: "key:k", .playPause: "key:k", .fullScreen: "key:f"], trackpad: [.menu: "key:cmd+[", .playPause: "click"]),
        Profile("Netflix", v: 4, ["site:netflix.com"], .trackpad, fullScreen: .remote,
                [.select: "key:space", .playPause: "key:space", .fullScreen: "key:f"], trackpad: [.menu: "key:cmd+[", .playPause: "click"]),
        // The cursor to pick a photo in a window; on the full screen swipes and clicks at the edges turn the photos,
        // Space plays a video, and Menu goes back to the photos and out of the full screen, which brings the cursor back.
        Profile("Google Photos", v: 2, ["site:photos.google.com"], .trackpad, fullScreen: .remote, freeSwipes: true,
                [.select: "key:space", .playPause: "key:space", .selectLeft: "key:left", .selectRight: "key:right"],
                trackpad: [.menu: "key:cmd+[", .playPause: "click"], remote: [.menu: "leavefullscreen"]),
        Profile("YouTube Music", v: 1, ["site:music.youtube.com"], .trackpad,
                [.left: "key:k", .right: "key:j", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "key:space", .playPause: "key:space"]),
        Profile("Presentation", v: 2, ["com.apple.iWork.Keynote", "com.apple.Keynote"], .remote, pointer: true,
                [.select: "key:right", .playPause: "key:alt+cmd+p"]),
    ]
}
