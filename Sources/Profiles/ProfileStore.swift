import Foundation

/// The user's profiles.json comes first; built-in profiles cover the apps it does not mention.
public final class ProfileStore {
    public private(set) var profiles = Profile.builtIn
    public private(set) var error: String?
    private let url: URL
    private var loaded: Date?

    public init(url: URL? = nil) {
        self.url = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ARemote/profiles.json")
        reloadIfChanged()
    }

    public func profile(for bundleID: String, site: String? = nil) -> Profile {
        let keys = [bundleID] + (site.map { ["site:" + $0] } ?? [])
        return (profiles + Profile.builtIn).first { p in keys.contains(where: p.apps.contains) } ?? .fallback
    }

    /// An invalid file keeps the last good profiles and reports `error`.
    @discardableResult public func reloadIfChanged() -> Bool {
        let changed = try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        guard changed != loaded else { return false }
        loaded = changed
        error = nil
        guard changed != nil else { profiles = Profile.builtIn; return true }
        do {
            let new = try JSONDecoder().decode([Profile].self, from: Data(contentsOf: url))
            let known = Set(Profile.Input.allCases.map(\.rawValue))
            if let bad = new.flatMap(\.actions.keys).first(where: { !known.contains($0) }) {
                error = "unknown input \"\(bad)\""
                return false
            }
            profiles = new
            return true
        } catch let DecodingError.dataCorrupted(c) { error = c.debugDescription
        } catch let DecodingError.keyNotFound(key, _) { error = "missing \"\(key.stringValue)\""
        } catch { self.error = error.localizedDescription }
        return false
    }

    /// Creates the file from the built-in profiles on first use; never overwrites it.
    public func fileForEditing() throws -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(Profile.builtIn).write(to: url, options: .withoutOverwriting)
        }
        return url
    }
}
