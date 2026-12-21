import AppKit
import Profiles

/// Commands one specific player with Apple events, whatever macOS considers "now playing".
final class PlayerControl {
    // Event class from each app's .sdef; the command codes are the same in both.
    private static let classes = ["com.spotify.client": "spfy", "com.apple.Music": "hook"]
    private static let commands: [Action.MediaKey: String] = [.playPause: "PlPs", .next: "Next", .previous: "Prev"]

    // Sending blocks while macOS shows its permission dialog, so keep it off the main thread.
    private let queue = DispatchQueue(label: "local.aremote.player")

    private var lastToggled: String?   // on `queue` only

    /// Plays or pauses the player that is playing; with none, the one paused last. `done` gets false when there is
    /// nothing to play or pause, but nothing at all when a player is too slow to say: a late Return may confirm anything.
    func toggleMusic(done: @escaping (Bool) -> Void) {
        let running = Self.classes.keys.sorted().filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        queue.async { [self] in
            let states = running.map { ($0, Self.state(of: $0)) }
            let paused = states.filter { $0.1 == .paused }.map(\.0)
            guard let app = states.first(where: { $0.1 == .playing })?.0 ?? paused.first(where: { $0 == lastToggled }) ?? paused.first else {
                if !states.contains(where: { $0.1 == .unknown }) { DispatchQueue.main.async { done(false) } }
                return
            }
            lastToggled = app
            logger.notice("music: \(app, privacy: .public)")
            send(.playPause, to: app) { _ in done(true) }
        }
    }

    private enum State { case playing, paused, stopped, unknown }

    /// `stopped` also when macOS does not let us ask.
    private static func state(of app: String) -> State {
        // "player state" of the application; the codes are the same in both.
        let property = NSAppleEventDescriptor.record()
        property.setDescriptor(.init(typeCode: fourCC("prop")), forKeyword: fourCC("want"))
        property.setDescriptor(.init(enumCode: fourCC("prop")), forKeyword: fourCC("form"))
        property.setDescriptor(.init(typeCode: fourCC("pPlS")), forKeyword: fourCC("seld"))
        property.setDescriptor(.null(), forKeyword: fourCC("from"))
        let event = NSAppleEventDescriptor(eventClass: fourCC("core"), eventID: fourCC("getd"),
                                           targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: app),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        guard let object = property.coerce(toDescriptorType: fourCC("obj ")) else { return .stopped }
        event.setParam(object, forKeyword: fourCC("----"))
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 1)
            switch reply.paramDescriptor(forKeyword: fourCC("----"))?.enumCodeValue {
            case fourCC("kPSP"), fourCC("kPSF"), fourCC("kPSR"): return .playing
            case fourCC("kPSp"): return .paused
            default: return .stopped
            }
        } catch {
            logger.error("player \(app, privacy: .public): \((error as NSError).code) \(error.localizedDescription, privacy: .public)")
            return (error as NSError).code == errAETimeout ? .unknown : .stopped
        }
    }

    /// `done` gets false when the app cannot be commanded: unknown app or no permission.
    func send(_ key: Action.MediaKey, to app: String, done: @escaping (Bool) -> Void) {
        guard let eventClass = Self.classes[app], let command = Self.commands[key] else { done(false); return }
        queue.async {
            let event = NSAppleEventDescriptor(eventClass: fourCC(eventClass), eventID: fourCC(command),
                                               targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: app),
                                               returnID: AEReturnID(kAutoGenerateReturnID),
                                               transactionID: AETransactionID(kAnyTransactionID))
            var sent = true
            do { _ = try event.sendEvent(options: [.noReply, .neverInteract], timeout: 2) } catch {
                sent = false
                logger.error("player \(app, privacy: .public): \((error as NSError).code) \(error.localizedDescription, privacy: .public)")
            }
            DispatchQueue.main.async { done(sent) }
        }
    }
}

private func fourCC(_ s: String) -> FourCharCode { s.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
