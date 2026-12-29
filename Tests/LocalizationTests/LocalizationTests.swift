import Foundation
import Testing

private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func matches(_ pattern: String, _ text: String) throws -> [String] {
    try NSRegularExpression(pattern: pattern).matches(in: text, range: NSRange(text.startIndex..., in: text))
        .map { String(text[Range($0.range(at: 1), in: text)!]) }
}

private func source() throws -> String {
    let dir = root.appendingPathComponent("Sources/ARemote")
    return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        .map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
}

private let ukrainian = NSDictionary(contentsOf: root.appendingPathComponent("Resources/uk.lproj/Localizable.strings")) as? [String: String] ?? [:]

@Test func everyTextIsTranslated() throws {
    let profiles = try matches(#"Profile\("([^"]+)""#, String(contentsOf: root.appendingPathComponent("Sources/Profiles/Profile.swift"), encoding: .utf8))
    let brands: Set = ["YouTube", "YouTube Music", "Netflix", "Apple TV", "Google Photos", "mpv"]
    let used = try Set(matches(#"\btr\("([^"]+)""#, source())).union(profiles).subtracting(brands)
    #expect(used.count > 40)
    #expect(used.subtracting(ukrainian.keys).sorted() == [], "missing translations")
    #expect(Set(ukrainian.keys).subtracting(used).sorted() == [], "unused translations")
}

@Test func placeholdersMatch() {
    for (key, text) in ukrainian { #expect(key.components(separatedBy: "%@").count == text.components(separatedBy: "%@").count, "\(key)") }
}

@Test func noUkrainianTextIsLeftInTheCode() throws {
    let left = try Set(matches(#""([^"\n]*[\u0400-\u04FF][^"\n]*)""#, source()))
    #expect(left == ["УКР", "АБВ"])   // labels of the keyboard keys
}
