import Foundation
import IOKit.hid

public struct MotionSample {
    public let x, y, z: Double                       // attitude quaternion; w is never negative and not sent
    public let rateX, rateY, rateZ: Double           // rad/s about the remote's own axes: right, nose, up from the buttons
    public let time: Double                          // s, the clock of ProcessInfo.systemUptime

    static let rateUnits = 1035.0   // per rad/s, measured against the change of the attitude

    /// Report 1: ID, 3 little-endian floats, 3 int16 of acceleration without gravity, 3 int16 of rotation rate.
    /// Nil for the filler that comes right after the sensors are switched on.
    public init?(_ report: Data, time: Double) {
        let b = [UInt8](report)
        guard b.count == 25, b[0] == 1, b[1...].contains(where: { $0 != b[1] }) else { return nil }
        func float(_ i: Int) -> Double {
            Double(Float(bitPattern: (0..<4).reduce(0) { $0 | UInt32(b[i + $1]) << (8 * UInt32($1)) }))
        }
        func rate(_ i: Int) -> Double { Double(Int16(bitPattern: UInt16(b[i]) | UInt16(b[i + 1]) << 8)) / Self.rateUnits }
        (x, y, z) = (float(1), float(5), float(9))
        let norm = x * x + y * y + z * z
        guard norm.isFinite, norm <= 1.001 else { return nil }
        (rateX, rateY, rateZ) = (rate(19), rate(21), rate(23))
        self.time = time
    }
}

/// The motion sensors of the A1962. They are silent until switched on. The only thing ever written to the remote is
/// the `InertialSensorState` property ("on" or "off") of Apple's own driver.
/// No other interface is opened. In particular the audio one is not: it carries the microphone.
public final class MotionSensors {
    public var onReport: (Data, Double) -> Void = { _, _ in }   // raw, time in s
    public var onLog: (String) -> Void = { _ in }
    public var logsInterfaces = false
    public var isConnected: Bool { sensor != nil }
    public private(set) var isOn = false

    private final class Sensor {
        let device: IOHIDDevice, size: Int, buffer: UnsafeMutablePointer<UInt8>
        init(_ d: IOHIDDevice) {
            device = d
            size = max(int(d, kIOHIDMaxInputReportSizeKey), 64)
            buffer = .allocate(capacity: size)
        }
        /// The device writes into the buffer until it is told to stop, also after a failed open.
        deinit {
            IOHIDDeviceRegisterInputReportWithTimeStampCallback(device, buffer, size, nil, nil)
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
            buffer.deallocate()
        }
    }

    /// Set while the remote may have its sensors on, so that a copy that was killed is cleaned up after by the next one.
    private static let leftOnKey = "motionSensorsOn"
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let queue = DispatchQueue(label: "local.aremote.motion")   // the driver waits for the remote's answer
    private var sensor: Sensor?
    private static let maxSilence = 0.5   // s; running sensors report about 67 times a second
    private var lastSign = 0.0            // s, of the last report or of switching the sensors on

    public init() {}

    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x4C, kIOHIDProductIDKey: 0x26D] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            Unmanaged<MotionSensors>.fromOpaque(ctx!).takeUnretainedValue().attach(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            let me = Unmanaged<MotionSensors>.fromOpaque(ctx!).takeUnretainedValue()
            guard me.sensor?.device == device else { return }
            me.sensor = nil
            me.onLog("motion sensors removed")
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        // As in ButtonSource, the manager itself is never opened: that would open every interface.
    }

    /// Remembered and sent again when the remote reconnects. Call it repeatedly while the sensors are needed: a press
    /// of Siri silences them, and the remote does not say so.
    public func setEnabled(_ on: Bool) {
        guard on != isOn else {
            if on, isConnected, ProcessInfo.processInfo.systemUptime - lastSign > Self.maxSilence {
                onLog("motion sensors are silent, restarting them")
                send(false)
                send(true)
            }
            return
        }
        isOn = on
        if isConnected { send(on) }
    }

    /// Before quitting: running sensors use up the remote's battery.
    public func stop() {
        setEnabled(false)
        queue.sync {}
    }

    private func attach(_ d: IOHIDDevice) {
        let page = int(d, kIOHIDPrimaryUsagePageKey), usage = int(d, kIOHIDPrimaryUsageKey)
        if logsInterfaces {
            let descriptor = IOHIDDeviceGetProperty(d, kIOHIDReportDescriptorKey as CFString) as? Data ?? Data()
            onLog(String(format: "INTERFACE page=0x%X usage=0x%X maxInput=%d maxFeature=%d descriptor=%@", page, usage,
                         int(d, kIOHIDMaxInputReportSizeKey), int(d, kIOHIDMaxFeatureReportSizeKey),
                         descriptor.map { String(format: "%02x", $0) }.joined()))
        }
        guard page == 0xFF00, usage == 0x10 else { return }

        let sensor = Sensor(d)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceRegisterInputReportWithTimeStampCallback(d, sensor.buffer, sensor.size, { ctx, _, _, _, _, bytes, length, time in
            let me = Unmanaged<MotionSensors>.fromOpaque(ctx!).takeUnretainedValue()
            me.lastSign = ProcessInfo.processInfo.systemUptime
            me.onReport(Data(bytes: bytes, count: length), Double(time) * timebase)
        }, Unmanaged.passUnretained(self).toOpaque())
        let r = IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
        onLog("motion sensors open -> \(describe(r))")
        guard r == kIOReturnSuccess else { return }
        self.sensor = sensor
        lastSign = ProcessInfo.processInfo.systemUptime + 0.5   // switched on only then, see below
        // The driver may still be starting when the interface appears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.isConnected else { return }
            if self.isOn || UserDefaults.standard.bool(forKey: Self.leftOnKey) { self.send(self.isOn) }
        }
    }

    private func send(_ on: Bool) {
        if on { lastSign = ProcessInfo.processInfo.systemUptime }
        let state = on ? "on" : "off"
        queue.async { [weak self] in
            if on { UserDefaults.standard.set(true, forKey: Self.leftOnKey) }   // here, in order with the removal below
            var it: io_iterator_t = 0
            IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleEmbeddedBluetoothSensors"), &it)
            defer { IOObjectRelease(it) }
            while case let s = IOIteratorNext(it), s != 0 {
                defer { IOObjectRelease(s) }
                let product = IORegistryEntryCreateCFProperty(s, kIOHIDProductIDKey as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Int
                guard product == 0x26D else { continue }
                let r = IORegistryEntrySetCFProperties(s, ["InertialSensorState": state] as CFDictionary)
                if !on, r == kIOReturnSuccess { UserDefaults.standard.removeObject(forKey: Self.leftOnKey) }
                DispatchQueue.main.async { self?.onLog("motion InertialSensorState=\(state) -> \(describe(r))") }
            }
        }
    }
}

private func int(_ d: IOHIDDevice, _ key: String) -> Int { IOHIDDeviceGetProperty(d, key as CFString) as? Int ?? -1 }
private func describe(_ r: IOReturn) -> String {
    String(format: "0x%08X %@", UInt32(bitPattern: r), r == kIOReturnSuccess ? "OK" : String(cString: mach_error_string(r)))
}
private let timebase: Double = {
    var t = mach_timebase_info_data_t()
    mach_timebase_info(&t)
    return Double(t.numer) / Double(t.denom) / 1e9
}()
