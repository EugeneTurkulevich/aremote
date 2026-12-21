import Foundation
import RemoteInput

/// Writes every report of the motion sensors to a file and one summary a second to the log.
final class MotionSource {
    var onLog: (String) -> Void = { _ in }

    private let sensors = MotionSensors()
    private var file: FileHandle?
    private var count = 0, last = "", silent = 0
    private var timer: Timer?

    func start(writingTo url: URL) {
        FileManager.default.createFile(atPath: url.path, contents: Data("# host time, s\treport ID\tlength\tbytes\n".utf8))
        file = try? FileHandle(forWritingTo: url)
        file?.seekToEndOfFile()
        onLog(file == nil ? "MOTION cannot write \(url.path)" : "MOTION raw reports: \(url.path)")
        sensors.logsInterfaces = true
        sensors.onLog = { [unowned self] in onLog($0) }
        sensors.onReport = { [unowned self] in report($0, $1) }
        sensors.start()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.summary() }
    }

    func setEnabled(_ on: Bool) {
        sensors.setEnabled(on)
        mark("sensors \(on ? "on" : "off")")
        if !sensors.isConnected { onLog("MOTION the remote is not connected: it will be told when it connects") }
    }

    func stop() { sensors.stop() }

    /// Puts a label between the reports, to tell rest from movement afterwards.
    func mark(_ label: String) {
        write("# \(seconds(ProcessInfo.processInfo.systemUptime))\t\(label)\n")
        onLog("MOTION mark: \(label)")
    }

    /// Between the reports, but not in the log.
    func note(_ text: String) { write("# \(seconds(ProcessInfo.processInfo.systemUptime))\t\(text)\n") }

    private func report(_ data: Data, _ time: Double) {
        count += 1
        last = data.map { String(format: "%02x", $0) }.joined()
        write("\(seconds(time))\t\(data.first ?? 0)\t\(data.count)\t\(last)\n")
    }

    private func summary() {
        guard sensors.isConnected else { return }
        if count == 0 {
            silent += 1
            if silent % 5 == 0 { onLog("MOTION 0 reports for \(silent) s (the interface is open)") }
            return
        }
        onLog("MOTION \(count)/s last=\(last)")
        (count, silent) = (0, 0)
    }

    private func write(_ s: String) { file?.write(Data(s.utf8)) }
    private func seconds(_ t: Double) -> String { String(format: "%.4f", t) }
}
