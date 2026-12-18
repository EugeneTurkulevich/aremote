import Foundation
import IOKit.hid

public struct ButtonEvent {
    public let usagePage: UInt32, usage: UInt32, value: Int
}

/// Reads the button interfaces of the Siri Remote A1962 (VID 0x4C, PID 0x26D).
/// Only consumer-page interfaces are opened: seizing the digitizer could cut off MultitouchSupport.
public final class ButtonSource {
    public var onEvent: (ButtonEvent) -> Void = { _ in }
    public var onLog: (String) -> Void = { _ in }
    public var onRemoved: () -> Void = {}
    public private(set) var seize = false

    public enum Status { case disconnected, busy, ready }
    public var status: Status { devices.isEmpty ? .disconnected : failed.isEmpty ? .ready : .busy }
    private var failed: [IOHIDDevice] = []

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: [IOHIDDevice] = []

    public init() {}

    public func start() {
        let matches = [1, 265].map { usage in
            [kIOHIDVendorIDKey: 0x4C, kIOHIDProductIDKey: 0x26D,
             kIOHIDPrimaryUsagePageKey: 12, kIOHIDPrimaryUsageKey: usage]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            Unmanaged<ButtonSource>.fromOpaque(ctx!).takeUnretainedValue().attach(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            let me = Unmanaged<ButtonSource>.fromOpaque(ctx!).takeUnretainedValue()
            me.devices.removeAll { $0 == device }
            me.failed.removeAll { $0 == device }
            me.onRemoved()
            me.onLog("HID removed: \(describe(device))")
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        // The manager itself is never opened: each device is opened separately to get its own IOReturn.
    }

    public func setSeize(_ on: Bool) {
        seize = on
        for d in devices {
            IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone))
            open(d)
        }
    }

    private func attach(_ d: IOHIDDevice) {
        devices.append(d)
        onLog("HID matched: \(describe(d))")
        let elements = IOHIDDeviceCopyMatchingElements(d, nil, 0) as? [IOHIDElement] ?? []
        for e in elements where [kIOHIDElementTypeInput_Misc, kIOHIDElementTypeInput_Button].contains(IOHIDElementGetType(e)) {
            onLog(String(format: "  element page=0x%X usage=0x%X bits=%d", IOHIDElementGetUsagePage(e),
                         IOHIDElementGetUsage(e), IOHIDElementGetReportSize(e)))
        }
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceRegisterInputValueCallback(d, { ctx, _, _, value in
            let me = Unmanaged<ButtonSource>.fromOpaque(ctx!).takeUnretainedValue()
            let e = IOHIDValueGetElement(value)
            me.onEvent(ButtonEvent(usagePage: IOHIDElementGetUsagePage(e), usage: IOHIDElementGetUsage(e),
                                   value: IOHIDValueGetIntegerValue(value)))
        }, Unmanaged.passUnretained(self).toOpaque())
        open(d)
    }

    private func open(_ d: IOHIDDevice) {
        let r = IOHIDDeviceOpen(d, IOOptionBits(seize ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
        onLog(String(format: "HID open seize=%@ %@ -> 0x%08X %@", "\(seize)", describe(d), UInt32(bitPattern: r),
                     r == kIOReturnSuccess ? "OK" : String(cString: mach_error_string(r))))
        failed.removeAll { $0 == d }
        guard r != kIOReturnSuccess else { return }
        failed.append(d)   // usually another remote app holds it: keep trying until it quits
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if let self, self.failed.contains(d) { self.open(d) }
        }
    }
}

private func describe(_ d: IOHIDDevice) -> String {
    func prop(_ k: String) -> Int { IOHIDDeviceGetProperty(d, k as CFString) as? Int ?? -1 }
    return "\(prop(kIOHIDPrimaryUsagePageKey))/\(prop(kIOHIDPrimaryUsageKey))"
}
