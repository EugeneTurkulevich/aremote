import AppKit
import Profiles

/// Posts synthetic mouse, scroll and media-key events. macOS drops them silently without permission.
final class EventOutput {
    private let source = CGEventSource(stateID: .hidSystemState)
    private let player = PlayerControl()
    var willMove: (CGPoint) -> Void = { _ in }
    var knownPosition: () -> CGPoint? = { nil }

    /// On a zoomed screen macOS takes the place of a low-level event for one on the enlarged picture, which still lags
    /// a little behind a moving cursor. Clicks go one level higher, where ordinary coordinates work as they are.
    private var clickTap: CGEventTapLocation { knownPosition() == nil ? .cghidEventTap : .cgSessionEventTap }
    private var held: CGMouseButton?
    private var clickCount: Int64 = 1
    private var lastDown = (time: 0.0, point: CGPoint.zero, button: CGMouseButton.left)
    private var scrollRest = CGPoint.zero
    private let naturalScroll = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true

    var cursor: CGPoint { knownPosition() ?? CGEvent(source: nil)?.location ?? .zero }

    /// Returns where the cursor goes: reading it back at once may give the old place.
    func move(dx: Double, dy: Double) -> CGPoint {
        let from = cursor
        let to = clamp(CGPoint(x: from.x + dx, y: from.y + dy), from: from)
        let type: CGEventType = held == .left ? .leftMouseDragged : held == .right ? .rightMouseDragged : .mouseMoved
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: to, mouseButton: held ?? .left) else { return from }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64((to.x - from.x).rounded()))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64((to.y - from.y).rounded()))
        if held != nil { e.setIntegerValueField(.mouseEventClickState, value: clickCount) }
        willMove(to)
        e.post(tap: .cghidEventTap)
        return to
    }

    /// Nudges the cursor by one point, reads it back and restores it. A moving mouse counts as "no": try again later.
    func checkPosting(_ done: @escaping (Bool) -> Void) {
        let start = cursor
        let target = CGPoint(x: start.x < 10 ? start.x + 1 : start.x - 1, y: start.y)
        func post(_ p: CGPoint) {
            CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
        post(target)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            let now = cursor
            let works = abs(now.x - target.x) < 0.01 && abs(now.y - target.y) < 0.01
            if works { post(start) }
            done(works)
        }
    }

    /// `asFinger`: the way the system setting makes a finger scroll. Otherwise the page follows the sign as with natural scrolling.
    func scroll(dx: Double, dy: Double, asFinger: Bool = true) {
        let sign = naturalScroll || !asFinger ? 1.0 : -1.0
        scrollRest.x += dx * sign
        scrollRest.y += dy * sign
        let x = scrollRest.x.rounded(.towardZero), y = scrollRest.y.rounded(.towardZero)
        guard x != 0 || y != 0 else { return }
        scrollRest.x -= x
        scrollRest.y -= y
        let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: Int32(y), wheel2: Int32(x), wheel3: 0)
        if let known = knownPosition() { e?.location = known }
        e?.post(tap: clickTap)
    }

    func press(_ button: CGMouseButton) {
        guard held == nil else { return }
        let p = cursor, now = ProcessInfo.processInfo.systemUptime
        let repeated = button == lastDown.button && now - lastDown.time < NSEvent.doubleClickInterval
            && hypot(p.x - lastDown.point.x, p.y - lastDown.point.y) < 6
        clickCount = repeated ? clickCount + 1 : 1
        lastDown = (now, p, button)
        held = button
        mouse(button == .left ? .leftMouseDown : .rightMouseDown, button, p)
    }

    func release(_ button: CGMouseButton) {
        guard held == button else { return }
        held = nil
        mouse(button == .left ? .leftMouseUp : .rightMouseUp, button, cursor)
    }

    /// Never leave a button stuck when the remote falls asleep or the app quits.
    func releaseAll() { if let held { release(held) } }

    /// Types text as is, whatever input language is active.
    func type(_ text: String) {
        let units = Array(text.utf16)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: text == " " ? 49 : 0, keyDown: down)
            e?.flags = []
            e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            e?.post(tap: .cghidEventTap)
        }
    }

    func perform(_ action: Action, app: String) {
        switch action {
        case .none: break
        case .click:
            // Like a finger: down and up at the same moment are not taken for an ordinary click everywhere.
            press(.left)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.release(.left) }
        case .closePlayer:
            let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if pid.map(FullScreen.closeUntitledWindow) != true { perform(Action("key:escape")!, app: app) }
        case .fullScreen:
            if !FullScreen.toggleActiveWindow() { perform(Action("key:ctrl+cmd+f")!, app: app) }
        case .leaveFullScreen:
            perform(Action("key:escape")!, app: app)
            // A site's own full screen ends with Escape: only what is left after it is changed.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                if !FullScreen.leave() { logger.error("could not leave the full screen") }
            }
        case .music:
            player.toggleMusic { [weak self] found in
                if !found { self?.perform(Action("key:return")!, app: app) }
            }
        case let .media(key): media(key)
        case let .player(key):
            player.send(key, to: app) { [weak self] sent in
                if !sent { self?.media(key) }
            }
        case let .key(key, modifiers): press(key, modifiers)
        }
    }

    private func press(_ key: Action.Key, _ modifiers: Set<Action.Modifier>) {
        var flags: CGEventFlags = []
        for m in modifiers {
            switch m {
            case .cmd: flags.insert(.maskCommand)
            case .shift: flags.insert(.maskShift)
            case .alt: flags.insert(.maskAlternate)
            case .ctrl: flags.insert(.maskControl)
            }
        }
        // A hardware arrow key carries these flags too, and some apps check them.
        if key.isArrow { flags.formUnion([.maskNumericPad, .maskSecondaryFn]) }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    func media(_ key: Action.MediaKey) {
        for state in [0xA, 0xB] {   // key down, key up
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: key.code << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private func mouse(_ type: CGEventType, _ button: CGMouseButton, _ p: CGPoint) {
        let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: button)
        // Not the modifiers of the shared state: a key we have just sent with Command leaves it there for a moment,
        // and a Command click opens a link in a new window.
        e?.flags = []
        e?.setIntegerValueField(.mouseEventClickState, value: clickCount)
        e?.post(tap: clickTap)
    }

    /// Keeps the cursor on a display: free movement between screens, a wall at the outer edges.
    private func clamp(_ p: CGPoint, from: CGPoint) -> CGPoint {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        let screens = ids.prefix(Int(count)).map(CGDisplayBounds)
        if screens.contains(where: { $0.contains(p) }) { return p }
        guard let s = screens.first(where: { $0.contains(from) }) ?? screens.first else { return p }
        return CGPoint(x: min(max(p.x, s.minX), s.maxX - 1), y: min(max(p.y, s.minY), s.maxY - 1))
    }
}
