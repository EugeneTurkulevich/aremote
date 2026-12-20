import CryptoKit
import Foundation
import Testing
@testable import Profiles

private func make(_ version: Int?, apps: [String] = ["a"], mode: Profile.Mode = .remote, _ actions: [String: String]) -> Profile {
    Profile(name: "P", version: version, apps: apps, mode: mode, actions: actions.mapValues { Action($0)! })
}

private func update(_ mine: Profile, from old: Profile, to new: Profile) -> Profile {
    ProfileUpdate.merge(user: [mine], base: [old], builtIn: [new]).user[0]
}

@Test func untouchedCopyBecomesTheNewProfile() {
    let old = make(1, ["select": "key:k"]), new = make(2, apps: ["a", "b"], mode: .trackpad, ["select": "key:space", "menu": "none"])
    let r = update(old, from: old, to: new)
    #expect(r.hasSameContent(as: new) && r.version == 2)
}

@Test func ownChangesSurviveAnUpdate() {
    let old = make(1, apps: ["a", "b"], ["select": "key:k", "left": "key:left", "up": "key:up"])
    let mine = make(1, apps: ["a", "mine"], ["select": "key:return", "left": "key:left", "right": "media:next"])   // also removed "up" and "b"
    let new = make(2, apps: ["a", "b", "c"], mode: .trackpad, ["select": "key:space", "left": "media:previous", "up": "key:up"])
    let r = update(mine, from: old, to: new)
    #expect(r.actions.mapValues(\.text) == ["select": "key:return", "left": "media:previous", "right": "media:next"])
    #expect(r.apps == ["a", "c", "mine"])
    #expect(r.mode == .trackpad && r.version == 2)
}

@Test func profilesWithoutVersionAreLeftAlone() {
    let new = make(2, ["select": "key:space"])
    let own = ProfileUpdate.merge(user: [make(nil, ["select": "key:k"])], base: [], builtIn: [new])
    #expect(own.updated.isEmpty && own.user[0].version == nil)
    // an exact copy from before versions existed starts to follow the built-in one
    let copy = ProfileUpdate.merge(user: [make(nil, ["select": "key:space"])], base: [], builtIn: [new])
    #expect(copy.user[0].version == 2 && copy.base.count == 1)
}

@Test func nothingToCompareWithMeansNoUpdate() {
    let r = ProfileUpdate.merge(user: [make(1, ["select": "key:k"])], base: [], builtIn: [make(2, ["select": "key:space"])])
    #expect(r.updated.isEmpty && r.user[0].version == 1)
}

@Test func storeUpdatesTheFileOnceAndKeepsTheOldOne() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aremote-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("profiles.json"), video = Profile.builtIn[0]
    let old = Profile(name: video.name, version: 0, apps: video.apps, mode: .trackpad, actions: [:])
    let mine = Profile(name: video.name, version: 0, apps: video.apps, mode: .trackpad, actions: ["menu": .none])
    let before = try JSONEncoder().encode([mine])
    try before.write(to: url)
    try JSONEncoder().encode([old]).write(to: dir.appendingPathComponent("profiles.base.json"))
    let store = ProfileStore(url: url)
    #expect(store.error == nil && store.updated == [video.name])
    #expect(store.profiles[0].mode == video.mode && store.profiles[0].actions["menu"] == Action.none)
    #expect(try Data(contentsOf: dir.appendingPathComponent("profiles.previous.json")) == before)
    #expect(!store.reloadIfChanged())
    #expect(ProfileStore(url: url).updated.isEmpty)
}

/// Copies are updated only when the version grows, so a change without a new version would never reach the users.
@Test func builtInProfilesChangeOnlyWithTheirVersion() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let now = try Profile.builtIn.map { p in
        "\(p.name) \(p.version ?? 0) " + SHA256.hash(data: try encoder.encode(p)).prefix(4).map { String(format: "%02x", $0) }.joined()
    }
    let known = [
        "Video 1 354f24dc",
        "Music 1 4ec0d902",
        "YouTube 1 c329fee7",
        "Netflix 1 2f24a8d2",
        "YouTube Music 1 61d496a1",
        "Presentation 1 bda092b1",
    ]
    #expect(now == known, "raise the version of the changed profile, then put the new line here")
}
