import AppKit
import ApplicationServices
import MenuModel

/// Asks the active app where text is being typed. Only the place is read, never the text.
enum FocusedField {
    /// In AppKit coordinates. nil when the app does not say, or nothing that takes text has the focus. May take a while.
    static func place(in pid: pid_t, screenTop: CGFloat) -> CGRect? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let v = value(app, kAXFocusedUIElementAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let element = v as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.2)
        guard let role = value(element, kAXRoleAttribute) as? String, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              let field = rect(value(element, "AXFrame")) else { return nil }
        var caret: CFTypeRef?
        if let range = value(element, kAXSelectedTextRangeAttribute) {
            AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &caret)
        }
        return KeyboardPlace.target(field: field, caret: rect(caret)).map {
            CGRect(x: $0.minX, y: screenTop - $0.maxY, width: $0.width, height: $0.height)
        }
    }

    private static func value(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    private static func rect(_ v: CFTypeRef?) -> CGRect? {
        guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        return AXValueGetValue(v as! AXValue, .cgRect, &r) ? r : nil
    }
}
