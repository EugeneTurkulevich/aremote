import Foundation
import Profiles

/// Commands one specific player with Apple events, whatever macOS considers "now playing".
final class PlayerControl {
    // Event class from each app's .sdef; the command codes are the same in both.
    private static let classes = ["com.spotify.client": "spfy", "com.apple.Music": "hook"]
    private static let commands: [Action.MediaKey: String] = [.playPause: "PlPs", .next: "Next", .previous: "Prev"]

    // Sending blocks while macOS shows its permission dialog, so keep it off the main thread.
    private let queue = DispatchQueue(label: "local.aremote.player")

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
