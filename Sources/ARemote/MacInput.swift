import CoreGraphics
import Foundation

/// Notices the Mac's own keyboard, trackpad or a mouse. The events ARemote posts for the remote carry its process,
/// all others come from somewhere else. It only listens and never looks at which key was pressed.
final class MacInput {
    var onUse: () -> Void = {}
    private var tap: CFMachPort?

    /// Needs the Accessibility permission; safe to call again. False when macOS refuses.
    @discardableResult func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.mouseMoved, .scrollWheel, .keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                    .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let callback: CGEventTapCallBack = { _, type, event, me in
            let me = Unmanaged<MacInput>.fromOpaque(me!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else if event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) {
                me.onUse()
            }
            return Unmanaged.passUnretained(event)
        }
        guard let new = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: types.reduce(0) { $0 | 1 << $1.rawValue }, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = new
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, new, 0), .commonModes)
        return true
    }
}
