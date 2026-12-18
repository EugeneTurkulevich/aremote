import Foundation

/// Sites installed as apps from Safari or Chrome. Safari gives each one a random bundle ID, so go by the address.
public enum WebApp {
    /// "netflix.com" for a web app, nil for an ordinary one.
    public static func site(of app: URL) -> String? {
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) else { return nil }
        let start = info["CrAppModeShortcutURL"] as? String ?? (info["Manifest"] as? [String: Any])?["start_url"] as? String
        guard let host = start.flatMap({ URL(string: $0)?.host }) else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Reads the disk: call it in the background.
    public static func installed(in root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")) -> [String: URL] {
        func contents(_ u: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        }
        let top = contents(root)
        let all = top + top.filter { $0.pathExtension != "app" }.flatMap(contents)
        return Dictionary(all.filter { $0.pathExtension == "app" }.compactMap { u in site(of: u).map { ($0, u) } },
                          uniquingKeysWith: { first, _ in first })
    }
}
