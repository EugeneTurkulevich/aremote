import Foundation

/// Backlight of the built-in keyboard, 0...1. There is no public API, so this uses the private CoreBrightness framework.
enum KeyboardBacklight {
    @objc private protocol Client {
        func copyKeyboardBacklightIDs() -> NSArray?
        @objc(brightnessForKeyboard:) func brightness(of keyboard: UInt64) -> Float
        @objc(setBrightness:forKeyboard:) func setBrightness(_ value: Float, of keyboard: UInt64) -> Bool
    }

    private static let client: (api: Client, keyboard: UInt64)? = {
        guard Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load() == true,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let object = type.init()
        let needed = ["copyKeyboardBacklightIDs", "brightnessForKeyboard:", "setBrightness:forKeyboard:"]
        guard needed.allSatisfy({ object.responds(to: NSSelectorFromString($0)) }) else { return nil }
        let api = unsafeBitCast(object, to: Client.self)
        guard let id = api.copyKeyboardBacklightIDs()?.firstObject as? NSNumber else { return nil }
        return (api, id.uint64Value)
    }()

    /// nil when there is no such keyboard.
    static var level: Float? { client.map { $0.api.brightness(of: $0.keyboard) } }

    @discardableResult static func set(_ level: Float) -> Bool {
        client.map { $0.api.setBrightness(level, of: $0.keyboard) } ?? false
    }
}
