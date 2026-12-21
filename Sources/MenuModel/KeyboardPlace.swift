import CoreGraphics

/// Where the on-screen keyboard stands: at the bottom of the screen or at the top.
public enum KeyboardPlace {
    case bottom, top

    public var other: KeyboardPlace { self == .bottom ? .top : .bottom }

    /// Moves only away from a field it covers, and only when the other place is free: it should not jump about while typing.
    public func avoiding(_ field: CGRect?, bottom: CGRect, top: CGRect) -> KeyboardPlace {
        func covers(_ p: KeyboardPlace) -> Bool { field.map { (p == .bottom ? bottom : top).intersects($0) } ?? false }
        return covers(self) && !covers(other) ? other : self
    }

    /// What must stay visible: the field, or the line with the caret when the field is as tall as a document.
    /// nil when that is not known: browsers give an empty place for the caret.
    public static func target(field: CGRect, caret: CGRect?) -> CGRect? {
        if field.height > 0, field.height <= 200 { return field }
        return caret.flatMap { $0.height > 0 && field.intersects($0.insetBy(dx: -1, dy: 0)) ? $0.insetBy(dx: -1, dy: -8) : nil }
    }
}
