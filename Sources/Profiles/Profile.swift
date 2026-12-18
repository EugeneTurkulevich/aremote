public struct Profile: Codable {
    public enum Mode: String, Codable { case trackpad, remote }
    public enum Input: String, CaseIterable { case up, down, left, right, select, menu, playPause, fullScreen }

    public let name: String                // built-in names are also translation keys
    public let apps: [String]              // bundle IDs, or "site:netflix.com" for web apps
    public let mode: Mode                  // chosen when the app comes to the front
    public let actions: [String: Action]   // Input name -> action; anything missing uses the fallback

    public func action(_ input: Input) -> Action {
        actions[input.rawValue] ?? Self.fallback.actions[input.rawValue] ?? .none
    }

    private init(_ name: String, _ apps: [String], _ mode: Mode, _ actions: [Input: String]) {
        self.name = name
        self.apps = apps
        self.mode = mode
        self.actions = Dictionary(uniqueKeysWithValues: actions.map { ($0.rawValue, Action($1)!) })
    }

    public static let fallback = Profile("Default", [], .trackpad, [
        .up: "key:up", .down: "key:down", .left: "key:left", .right: "key:right",
        .select: "key:return", .menu: "key:escape", .playPause: "media:playPause",
        .fullScreen: "fullscreen",
    ])

    public static let builtIn = [
        Profile("Video", ["com.colliderli.iina", "com.apple.QuickTimePlayerX", "com.apple.TV"], .remote,
                [.select: "key:space", .playPause: "key:space"]),
        Profile("Music", ["com.apple.Music", "com.spotify.client"], .remote,
                [.left: "player:previous", .right: "player:next", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "player:playPause", .playPause: "player:playPause"]),
        // Web apps. They cannot be scripted, so use the sites' own shortcuts.
        Profile("YouTube", ["site:youtube.com"], .trackpad,
                [.select: "key:k", .playPause: "key:k", .fullScreen: "key:f"]),
        Profile("Netflix", ["site:netflix.com"], .trackpad,
                [.select: "key:space", .playPause: "key:space", .fullScreen: "key:f"]),
        Profile("YouTube Music", ["site:music.youtube.com"], .trackpad,
                [.left: "key:k", .right: "key:j", .up: "media:volumeUp", .down: "media:volumeDown",
                 .select: "key:space", .playPause: "key:space"]),
        Profile("Presentation", ["com.apple.iWork.Keynote", "com.apple.Keynote"], .remote,
                [.select: "key:right", .playPause: "key:alt+cmd+p"]),
    ]
}
