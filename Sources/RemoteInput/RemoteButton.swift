/// Buttons of the A1962, with the HID usages observed on the real remote.
public enum RemoteButton {
    case menu, tv, siri, playPause, volumeUp, volumeDown, touchpad

    public init?(_ e: ButtonEvent) {
        switch (e.usagePage, e.usage) {
        case (0x01, 0x86): self = .menu
        case (0x0C, 0x60): self = .tv
        case (0x0C, 0x04): self = .siri
        case (0x0C, 0xCD): self = .playPause
        case (0x0C, 0xE9): self = .volumeUp
        case (0x0C, 0xEA): self = .volumeDown
        case (0x0C, 0x80): self = .touchpad
        default: return nil
        }
    }
}
