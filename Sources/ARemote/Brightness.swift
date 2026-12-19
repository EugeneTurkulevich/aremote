import CoreGraphics
import Foundation

/// Display brightness, 0...1. There is no public API, so this uses the private DisplayServices framework.
enum Brightness {
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static func symbol<F>(_ name: String, _: F.Type) -> F? { dlsym(lib, name).map { unsafeBitCast($0, to: F.self) } }
    private static let getter = symbol("DisplayServicesGetBrightness", (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
    private static let setter = symbol("DisplayServicesSetBrightness", (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)

    /// nil when the display cannot be controlled, for example most external ones.
    static func value(of display: CGDirectDisplayID) -> Float? {
        var v: Float = 0
        guard let getter, setter != nil, getter(display, &v) == 0 else { return nil }
        return v
    }

    /// One step is a sixteenth, like the keyboard keys. It stops above zero: with the backlight off the menu could not be seen.
    static func change(of display: CGDirectDisplayID, by steps: Int) {
        guard let now = value(of: display) else { return }
        let target = min(1, max(1 / 16, ((now * 16).rounded() + Float(steps)) / 16))
        if let status = setter?(display, target), status != 0 { NSLog("ARemote brightness: failed, %d", status) }
    }
}
