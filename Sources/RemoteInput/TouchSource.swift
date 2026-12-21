import CMultitouch
import Foundation
import IOKit

public struct Touch {
    public let id: Int32, state: Int32
    public let x: Float, y: Float
    public let timestamp: Double
    public let size: Float, major: Float, minor: Float   // how much of the finger touches: total signal, axes of its ellipse
}

/// Reads the remote's touch surface through the private MultitouchSupport framework.
public final class TouchSource {
    public static let remoteFamilyID: Int32 = 161   // A1962, read from ioreg

    public var onFrame: ([Touch]) -> Void = { _ in }  // main queue
    public var onLog: (String) -> Void = { _ in }

    fileprivate static weak var current: TouchSource?  // the C callback carries no context
    private var list: CFArray?       // keeps the MTDeviceRefs alive
    private var port: IONotificationPortRef?

    public init() {}

    public func start() {
        guard cmt_load() else { onLog("MT: framework or symbol missing"); return }
        Self.current = self
        port = IONotificationPortCreate(kIOMainPortDefault)
        IONotificationPortSetDispatchQueue(port, .main)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOServiceMatchingCallback = { ctx, it in
            var found = false
            while case let s = IOIteratorNext(it), s != 0 { found = true; IOObjectRelease(s) }
            if found { Unmanaged<TouchSource>.fromOpaque(ctx!).takeUnretainedValue().attach() }
        }
        // Fires for devices already present and for every reconnect. Draining the iterator arms it.
        var it: io_iterator_t = 0
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification,
                                         IOServiceMatching("AppleMultitouchDevice"), callback, ctx, &it)
        callback(ctx, it)
    }

    private func attach() {
        guard let l = cmt_create_device_list()?.takeRetainedValue() else { onLog("MT: no device list"); return }
        list = l
        for i in 0..<CFArrayGetCount(l) {
            guard let raw = CFArrayGetValueAtIndex(l, i) else { continue }
            let d = UnsafeMutableRawPointer(mutating: raw)
            let family = cmt_family_id(d)
            onLog("MT device #\(i) family=\(family) builtin=\(cmt_is_builtin(d))")
            guard family == Self.remoteFamilyID else { continue }
            let r = cmt_start(d) { _, touches, count, _, _ in
                let frame = (0..<Int(count)).compactMap { i -> Touch? in
                    guard let t = touches?[i] else { return nil }
                    return Touch(id: t.pathIndex, state: t.state, x: t.normalized.position.x,
                                 y: t.normalized.position.y, timestamp: t.timestamp,
                                 size: t.zTotal, major: t.majorAxis, minor: t.minorAxis)
                }
                DispatchQueue.main.async { TouchSource.current?.onFrame(frame) }
                return 0
            }
            onLog("MT start remote -> \(r)")
        }
    }
}
