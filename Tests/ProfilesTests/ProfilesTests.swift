import Foundation
import Testing
@testable import Profiles

private func tempURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("aremote-\(UUID().uuidString)/profiles.json")
}

@Test func actionTextRoundTrips() {
    for text in ["none", "fullscreen", "media:next", "player:playPause", "key:left", "key:cmd+alt+p"] { #expect(Action(text)?.text == text) }
    for text in ["", "key:", "key:foo+left", "key:cmd+", "media:boom", "player:volumeUp", "left"] { #expect(Action(text) == nil, "\(text)") }
}

@Test func missingActionsFallBack() {
    let store = ProfileStore(url: tempURL())
    let video = store.profile(for: "com.colliderli.iina")
    #expect(video.mode(fullScreen: true) == .remote)
    #expect(video.action(.select).text == "key:space")
    #expect(video.action(.left).text == "key:left")
    #expect(store.profile(for: "com.example.unknown").mode == .trackpad)
}

@Test func fullScreenIsTheVideoOnSitesAndTheWindowElsewhere() {
    let store = ProfileStore(url: tempURL())
    #expect(store.profile(for: "x", site: "youtube.com").action(.fullScreen).text == "key:f")
    #expect(store.profile(for: "com.apple.TV").action(.fullScreen) == .fullScreen)
}

@Test func playGoesToTheActivePlayer() {
    let store = ProfileStore(url: tempURL())
    func play(_ id: String, _ site: String? = nil) -> String { store.profile(for: id, site: site).action(.playPause).text }
    #expect(play("com.spotify.client") == "player:playPause")
    #expect(play("com.google.Chrome.app.x", "youtube.com") == "key:k")
    #expect(play("com.apple.Safari.WebApp.x", "netflix.com") == "key:space")
    #expect(play("com.apple.finder") == "media:playPause")
}

@Test func webAppsAreFoundByAddress() throws {
    let root = tempURL().deletingLastPathComponent()
    defer { try? FileManager.default.removeItem(at: root) }
    let apps: [(String, NSDictionary)] = [
        ("Netflix.app", ["Manifest": ["start_url": "https://www.netflix.com/browse"]]),
        ("Chrome Apps.localized/YouTube.app", ["CrAppModeShortcutURL": "https://www.youtube.com/?feature=ytca"]),
        ("Plain.app", ["CFBundleIdentifier": "x"]),
    ]
    for (path, info) in apps {
        let dir = root.appendingPathComponent(path + "/Contents")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try info.write(to: dir.appendingPathComponent("Info.plist"))
    }
    let found = WebApp.installed(in: root)
    #expect(Set(found.keys) == ["netflix.com", "youtube.com"])
    #expect(found["netflix.com"]?.lastPathComponent == "Netflix.app")
}

@Test func editedFileIsCreatedOnceAndReadBack() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = ProfileStore(url: url)
    #expect(try store.fileForEditing() == url)
    #expect(store.reloadIfChanged())
    #expect(store.error == nil)
    #expect(store.profiles.count == Profile.builtIn.count)
    let before = try Data(contentsOf: url)
    _ = try store.fileForEditing()
    #expect(try Data(contentsOf: url) == before)
}

@Test func userFileWinsButKeepsOtherBuiltIns() throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(#"[{"name":"Mine","apps":["com.spotify.client"],"mode":"trackpad","actions":{}}]"#.utf8).write(to: url)
    let store = ProfileStore(url: url)
    #expect(store.error == nil)
    #expect(store.profile(for: "com.spotify.client").name == "Mine")
    #expect(store.profile(for: "com.colliderli.iina").name == "Video")
}

@Test(arguments: ["{", #"[{"name":"x","apps":["a"],"mode":"remote","actions":{"left":"boom"}}]"#,
                  #"[{"name":"x","apps":["a"],"mode":"remote","actions":{"lefft":"key:left"}}]"#])
func brokenFileKeepsBuiltInProfiles(_ json: String) throws {
    let url = tempURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(json.utf8).write(to: url)
    let store = ProfileStore(url: url)
    #expect(store.error != nil)
    #expect(store.profiles.count == Profile.builtIn.count)
}

@Test func aClickAtTheEdgesSkipsInPlayersAndSelectsElsewhere() {
    let store = ProfileStore(url: tempURL())
    #expect(store.profile(for: "com.colliderli.iina").action(.selectLeft).text == "media:previous")
    #expect(store.profile(for: "com.spotify.client").action(.selectRight).text == "media:next")
    let keynote = store.profile(for: "com.apple.Keynote")
    #expect(keynote.action(.selectLeft) == keynote.action(.select))
}

@Test func playConfirmsInTrackpadModeUnlessTheProfileHasItsOwnKey() {
    let store = ProfileStore(url: tempURL())
    #expect(store.profile(for: "com.apple.finder").action(.playPause, in: .trackpad).text == "key:return")
    #expect(store.profile(for: "com.apple.finder").action(.playPause, in: .remote).text == "media:playPause")
    #expect(store.profile(for: "x", site: "youtube.com").action(.playPause, in: .trackpad).text == "key:k")
    #expect(store.profile(for: "com.colliderli.iina").action(.playPause, in: .trackpad).text == "key:space")
    #expect(store.profile(for: "com.apple.finder").action(.menu, in: .trackpad).text == "key:escape")
}

@Test func videoTakesTheRemoteOnlyOnTheWholeScreen() {
    let store = ProfileStore(url: tempURL())
    let iina = store.profile(for: "com.colliderli.iina")
    #expect(iina.mode(fullScreen: false) == .trackpad && iina.mode(fullScreen: true) == .remote)
    let netflix = store.profile(for: "x", site: "netflix.com")
    #expect(netflix.mode(fullScreen: true) == .remote)
    let spotify = store.profile(for: "com.spotify.client")
    #expect(spotify.mode(fullScreen: false) == .remote && spotify.mode(fullScreen: true) == .remote)
}

@Test func aFullScreenModeIsReadFromTheFile() throws {
    let json = #"[{"name": "Mine", "apps": ["a"], "mode": "trackpad", "fullScreenMode": "remote", "actions": {}}]"#
    let p = try JSONDecoder().decode([Profile].self, from: Data(json.utf8))[0]
    #expect(p.mode(fullScreen: true) == .remote)
    let plain = try JSONDecoder().decode([Profile].self, from: Data(#"[{"name": "M", "apps": [], "mode": "remote", "actions": {}}]"#.utf8))[0]
    #expect(plain.fullScreenMode == nil && plain.mode(fullScreen: true) == .remote)
}
