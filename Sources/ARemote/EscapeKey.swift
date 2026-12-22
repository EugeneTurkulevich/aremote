import Carbon.HIToolbox

/// Escape on the Mac's own keyboard, taken only while an overlay is open: without the remote there is no other way
/// to close it. A hot key, because the overlays never have the focus and the app behind must not get this Escape.
enum EscapeKey {
    private static var key: EventHotKeyRef?
    private static var action: () -> Void = {}
    private static var isListening = false

    static func start(_ action: @escaping () -> Void) {
        stop()
        self.action = action
        if !isListening {
            var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            isListening = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                EscapeKey.action()
                return noErr
            }, 1, &pressed, nil, nil) == noErr
        }
        let id = EventHotKeyID(signature: 0x4152_4D54, id: 1)   // "ARMT"
        let status = RegisterEventHotKey(UInt32(kVK_Escape), 0, id, GetApplicationEventTarget(), 0, &key)
        if status != noErr { logger.error("no Escape key: \(status)") }
    }

    static func stop() {
        if let key { UnregisterEventHotKey(key) }
        key = nil
        action = {}
    }
}
