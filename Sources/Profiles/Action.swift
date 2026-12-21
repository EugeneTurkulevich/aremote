/// What a button or swipe does. Text form: "none", "click", "fullscreen", "media:next", "player:next", "key:cmd+shift+left".
/// "media" is a media key: macOS picks the app. "player" goes to the active app itself (Music, Spotify).
public enum Action: Equatable {
    case none
    case click        // the left button, where the cursor is
    case closePlayer  // the window in focus if it has no title, as a player's window, and is not on the full screen; Escape otherwise
    case fullScreen   // of the active window
    case leaveFullScreen   // Escape, so the app goes back, then the window leaves the full screen
    case music        // play or pause Spotify or Music, whichever has something playing or paused; Return when neither has
    case media(MediaKey)
    case player(MediaKey)
    case key(Key, Set<Modifier>)

    public enum MediaKey: String, CaseIterable {
        case volumeUp, volumeDown, playPause, next, previous
        public var code: Int {   // NX_KEYTYPE_*
            switch self {
            case .volumeUp: 0
            case .volumeDown: 1
            case .playPause: 16
            case .next: 17
            case .previous: 18
            }
        }
    }

    public enum Modifier: String, CaseIterable { case cmd, shift, alt, ctrl }

    public struct Key: Equatable {
        public let name: String, code: UInt16
        public var isArrow: Bool { (123...126).contains(code) }
    }

    /// Virtual key codes: positions on the keyboard, so they do not depend on the input language.
    static let codes: [String: UInt16] = [
        "left": 123, "right": 124, "down": 125, "up": 126,
        "return": 36, "tab": 48, "[": 33, "]": 30, "space": 49, "delete": 51, "escape": 53,
        "home": 115, "pageup": 116, "end": 119, "pagedown": 121,
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
        "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
    ]

    public init?(_ text: String) {
        if text == "none" { self = .none; return }
        if text == "fullscreen" { self = .fullScreen; return }
        if text == "leavefullscreen" { self = .leaveFullScreen; return }
        if text == "music" { self = .music; return }
        if text == "click" { self = .click; return }
        if text == "closeplayer" { self = .closePlayer; return }
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "media":
            guard let key = MediaKey(rawValue: parts[1]) else { return nil }
            self = .media(key)
        case "player":
            guard let key = MediaKey(rawValue: parts[1]), [.playPause, .next, .previous].contains(key) else { return nil }
            self = .player(key)
        case "key":
            var names = parts[1].lowercased().split(separator: "+").map(String.init)
            guard let name = names.popLast(), let code = Self.codes[name] else { return nil }
            let modifiers = names.compactMap(Modifier.init)
            guard modifiers.count == names.count else { return nil }
            self = .key(Key(name: name, code: code), Set(modifiers))
        default: return nil
        }
    }

    public var text: String {
        switch self {
        case .none: "none"
        case .click: "click"
        case .closePlayer: "closeplayer"
        case .fullScreen: "fullscreen"
        case .leaveFullScreen: "leavefullscreen"
        case .music: "music"
        case let .media(key): "media:\(key.rawValue)"
        case let .player(key): "player:\(key.rawValue)"
        case let .key(key, modifiers):
            "key:" + (Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [key.name]).joined(separator: "+")
        }
    }
}

extension Action: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let text = try c.decode(String.self)
        guard let action = Action(text) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "unknown action \"\(text)\"")
        }
        self = action
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }
}
