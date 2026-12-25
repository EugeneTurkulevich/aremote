import CoreBluetooth
import Foundation
import IOKit.hid

/// Drops the Bluetooth link of the remote, so that it connects anew. Nothing else is known to clear a touch sensor
/// that keeps reporting fingers nobody put there: the touches come from the remote itself.
public final class RemoteLink: NSObject, CBCentralManagerDelegate {
    public enum Outcome { case dropped, notConnected, denied, failed }
    public var onLog: (String) -> Void = { _ in }

    // Made on first use: creating it is what makes macOS ask for the Bluetooth permission.
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?   // CoreBluetooth does not keep it alive
    private var done: ((Outcome) -> Void)?
    private var timeout: DispatchWorkItem?

    /// `done` is called once, on the main queue. The remote comes back in a few seconds while it is being handled, or else at the next button press.
    public func reconnect(_ done: @escaping (Outcome) -> Void) {
        guard self.done == nil else { return }
        self.done = done
        let work = DispatchWorkItem { [weak self] in self?.finish(.failed, "timed out") }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
        if let central { proceed(central) } else { central = CBCentralManager(delegate: self, queue: .main) }
    }

    public func centralManagerDidUpdateState(_ central: CBCentralManager) { proceed(central) }

    private func proceed(_ central: CBCentralManager) {
        guard done != nil, peripheral == nil else { return }
        switch central.state {
        case .poweredOn: break
        case .unauthorized: return finish(.denied, "no Bluetooth permission")
        case .unknown, .resetting: return   // the state follows
        default: return finish(.failed, "Bluetooth state \(central.state.rawValue)")
        }
        guard let id = Self.connectedRemote(), let p = central.retrievePeripherals(withIdentifiers: [id]).first else {
            return finish(.notConnected, "the remote is not connected")
        }
        peripheral = p
        // The system holds the link. Only after this app has joined it does the forced cancel below take it down.
        central.connect(p)
    }

    public func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        // Private. The public cancelPeripheralConnection(_:) lets go of this app's share only, and
        // IOBluetoothDevice.closeConnection() reports success and leaves a Bluetooth LE link as it is.
        let force = NSSelectorFromString("cancelPeripheralConnection:force:")
        guard central.responds(to: force) else {
            central.cancelPeripheralConnection(p)
            return finish(.failed, "this macOS has no forced disconnect")
        }
        typealias Cancel = @convention(c) (AnyObject, Selector, CBPeripheral, Bool) -> Void
        unsafeBitCast(central.method(for: force), to: Cancel.self)(central, force, p, true)
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        finish(.failed, "connect: \(error?.localizedDescription ?? "?")")
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        finish(.dropped, "link dropped")
    }

    private func finish(_ outcome: Outcome, _ note: String) {
        guard let done else { return }
        if outcome != .dropped, let peripheral { central?.cancelPeripheralConnection(peripheral) }
        timeout?.cancel()
        (timeout, peripheral, self.done) = (nil, nil, nil)
        onLog("reconnect: \(note)")
        done(outcome)
    }

    /// What CoreBluetooth knows the remote by. Its HID devices carry it, and they exist only while it is connected.
    private static func connectedRemote() -> UUID? {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x4C, kIOHIDProductIDKey: 0x26D] as CFDictionary)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        return devices.lazy.compactMap { IOHIDDeviceGetProperty($0, kIOHIDPhysicalDeviceUniqueIDKey as CFString) as? String }
            .compactMap(UUID.init).first
    }
}
