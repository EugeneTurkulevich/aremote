import AppKit

/// The system Cmd-Tab list. macOS has no call for it, so Command is held down until something is chosen.
/// A Command key left down would break the real keyboard: every way out of here must release it.
final class AppSwitcher {
    private(set) var isOpen = false
    var onClose: () -> Void = {}

    private let source = CGEventSource(stateID: .hidSystemState)
    private var timeout: Timer?

    func open() {
        guard !isOpen else { return }
        isOpen = true
        let before = Self.systemWindows()
        key(55, true, .maskCommand)
        tab()
        restartTimeout()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            logger.notice("switcher: new windows \(Self.systemWindows().subtracting(before).sorted(), privacy: .public)")
        }
    }

    /// Tab rather than arrows: should the list not be there, Cmd-arrow would act on the text in the active app.
    func move(forward: Bool) {
        guard isOpen else { return }
        tab(back: !forward)
        restartTimeout()
    }

    func choose() { close(cancel: false) }
    func cancel() { close(cancel: true) }

    private func close(cancel: Bool) {
        guard isOpen else { return }
        isOpen = false
        timeout?.invalidate()
        if cancel { tap(53, .maskCommand) }
        key(55, false, [])
        logger.notice("switcher: \(cancel ? "cancelled" : "chosen", privacy: .public)")
        onClose()
    }

    private func restartTimeout() {
        timeout?.invalidate()
        let t = Timer(timeInterval: 10, repeats: false) { [weak self] _ in self?.cancel() }
        RunLoop.main.add(t, forMode: .common)
        timeout = t
    }

    private func tab(back: Bool = false) { tap(48, back ? [.maskCommand, .maskShift] : .maskCommand) }

    private func tap(_ code: CGKeyCode, _ flags: CGEventFlags) {
        key(code, true, flags)
        key(code, false, flags)
    }

    private func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) {
        let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
    }

    /// For the log only: shows whether the list has really appeared.
    private static func systemWindows() -> Set<String> {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(all.compactMap { w in
            guard let owner = w[kCGWindowOwnerName as String] as? String, ["Dock", "WindowManager"].contains(owner),
                  let id = w[kCGWindowNumber as String] as? Int, let layer = w[kCGWindowLayer as String] as? Int else { return nil }
            return "\(owner) layer \(layer) #\(id)"
        })
    }
}
