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
    public let apps: [String]              // bundle IDs, or "site:netflix.com" for web apps
    public let mode: Mode                  // chosen when the app comes to the front
    public let fullScreenMode: Mode?       // while its full-screen window is in front; nil: the same as `mode`
    public let actions: [String: Action]   // Input name -> action; anything missing uses the fallback

    public func action(_ input: Input) -> Action {
        actions[input.rawValue] ?? Self.fallback.actions[input.rawValue] ?? input.standIn.map(action) ?? .none
    }

    /// In trackpad mode Play confirms, like Return, unless the app's profile has a key of its own for it:
    /// a video site or a presentation still needs Play to play.
    public func action(_ input: Input, in mode: Mode) -> Action {
        let own = self.name != Self.fallback.name || !apps.isEmpty ? actions[input.rawValue] : nil
        if input == .playPause, mode == .trackpad, own == nil { return Action("key:return")! }
        return action(input)
    }

    init(name: String, version: Int?, apps: [String], mode: Mode, fullScreenMode: Mode? = nil, actions: [String: Action]) {
        self.name = name
        self.version = version
        self.apps = apps
        self.mode = mode
        self.fullScreenMode = fullScreenMode
        self.actions = actions
    }

    private init(_ name: String, v version: Int? = nil, _ apps: [String], _ mode: Mode, fullScreen: Mode? = nil, _ actions: [Input: String]) {
        self.init(name: name, version: version, apps: apps, mode: mode, fullScreenMode: fullScreen,
                  actions: Dictionary(uniqueKeysWithValues: actions.map { ($0.rawValue, Action($1)!) }))
    }

    public func mode(fullScreen: Bool) -> Mode { fullScreen ? fullScreenMode ?? mode : mode }

    /// Versions are not compared.
    func hasSameContent(as other: Profile) -> Bool {
        name == other.name && Set(apps) == Set(other.apps) && mode == other.mode && fullScreenMode == other.fullScreenMode
            && actions == other.actions
    }

    public static let fallback = Profile("Default", [], .trackpad, [
        .up: "key:up", .down: "key:down", .left: "key:left", .right: "key:right",
        .select: "key:return", .menu: "key:escape", .playPause: "media:playPause",
        .fullScreen: "fullscreen",
    ])

    public static let builtIn = [
        // A click at the edges: the media keys, which go back to the start first, like the keys of the keyboard.
        // Video: the cursor in a window, to pick a file or an episode; the remote while it plays on the whole screen.
        Profile("Video", v: 3, ["com.colliderli.iina", "com.apple.QuickTimePlayerX", "com.apple.TV"], .trackpad, fullScreen: .remote,
                [.select: "key:space", .playPause: "key:space", .selectLeft: "media:previous", .selectRight: "media:next"]),
        Profile("Music", v: 2, ["com.apple.Music", "com.spotify.client"], .remote,
                [.left: "player:previous", .right: "player:next", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "player:playPause", .playPause: "player:playPause", .selectLeft: "media:previous", .selectRight: "media:next"]),
        // Web apps. They cannot be scripted, so use the sites' own shortcuts.
        Profile("YouTube", v: 2, ["site:youtube.com"], .trackpad, fullScreen: .remote,
                [.select: "key:k", .playPause: "key:k", .fullScreen: "key:f"]),
        Profile("Netflix", v: 2, ["site:netflix.com"], .trackpad, fullScreen: .remote,
                [.select: "key:space", .playPause: "key:space", .fullScreen: "key:f"]),
        Profile("YouTube Music", v: 1, ["site:music.youtube.com"], .trackpad,
                [.left: "key:k", .right: "key:j", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "key:space", .playPause: "key:space"]),
        Profile("Presentation", v: 1, ["com.apple.iWork.Keynote", "com.apple.Keynote"], .remote,
                [.select: "key:right", .playPause: "key:alt+cmd+p"]),
    ]
}
