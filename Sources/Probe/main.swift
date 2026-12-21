import AppKit
import ApplicationServices
import AudioToolbox
import IOKit.hid
import RemoteInput

final class Log {
    let view = NSTextView()
    private let file: FileHandle
    private let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f }()
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ARemote")
    init() {
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("probe.log")
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        file = try! FileHandle(forWritingTo: url)
        file.seekToEndOfFile()
    }
    func callAsFunction(_ s: String) {
        let line = "\(fmt.string(from: Date())) \(s)\n"
        file.write(Data(line.utf8))
        view.textStorage?.append(NSAttributedString(string: line, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.textColor]))
        view.scrollToEndOfDocument(nil)
    }
}

/// Output volume, to see whether the system also reacts to the volume buttons.
func systemVolume() -> Float? {
    var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                          mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr else { return nil }
    var volume = Float(0)
    size = UInt32(MemoryLayout<Float>.size)
    addr.mSelector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    addr.mScope = kAudioDevicePropertyScopeOutput
    return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &volume) == noErr ? volume : nil
}

final class App: NSObject, NSApplicationDelegate {
    let log = Log(), buttons = ButtonSource(), touch = TouchSource(), motion = MotionSource()
    var window: NSWindow!
    lazy var motionSwitch = NSButton(checkboxWithTitle: "5. Motion sensors on", target: self, action: #selector(toggleMotion))
    var lastStates: [Int32: Int32] = [:], frames = 0, bad = 0

    func applicationDidFinishLaunching(_: Notification) {
        buildWindow()
        let v = ProcessInfo.processInfo.operatingSystemVersionString
        log("=== probe start, macOS \(v)")
        let others = NSWorkspace.shared.runningApplications.compactMap(\.localizedName)
            .filter { ["SiriMote", "Remote Buddy"].contains($0) }
        if !others.isEmpty { log("WARNING: also running: \(others) - results are not reliable") }
        logPermissions()
        buttons.onLog = { [log] in log($0) }
        touch.onLog = { [log] in log($0) }
        buttons.onEvent = { [unowned self] in button($0) }
        touch.onFrame = { [unowned self] in frame($0) }
        buttons.start()
        touch.start()
        motion.onLog = { [log] in log($0) }
        motion.start(writingTo: log.dir.appendingPathComponent("motion.log"))
        if CommandLine.arguments.contains("--motion") { motionSwitch.performClick(nil) }
    }

    func applicationWillTerminate(_: Notification) { motion.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }

    private func button(_ e: ButtonEvent) {
        motion.note(String(format: "BUTTON 0x%X/0x%X %d", e.usagePage, e.usage, e.value))
        let before = systemVolume()
        log(String(format: "BUTTON page=0x%X usage=0x%X value=%d seize=%@", e.usagePage, e.usage, e.value, "\(buttons.seize)"))
        guard e.usagePage == 0x0C, [0xE9, 0xEA].contains(e.usage), e.value != 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [log] in
            let after = systemVolume()
            log("  system volume \(before.map { "\($0)" } ?? "n/a") -> \(after.map { "\($0)" } ?? "n/a")")
        }
    }

    private func frame(_ touches: [Touch]) {
        frames += 1
        motion.note("TOUCH " + touches.map { String(format: "%d:%d:%.2f:%.2f:%.2f", $0.id, $0.state, $0.x, $0.y, $0.size) }.joined(separator: " "))
        for t in touches {
            let valid = (0...1).contains(t.x) && (0...1).contains(t.y) && (1...7).contains(t.state) && t.timestamp > 0
            if !valid { bad += 1 }
            if lastStates[t.id] != t.state || frames % 15 == 0 || (!valid && bad < 20) {
                log(String(format: "TOUCH id=%d state=%d x=%.3f y=%.3f t=%.3f frames=%d invalid=%d",
                           t.id, t.state, t.x, t.y, t.timestamp, frames, bad))
            }
            lastStates[t.id] = t.state
        }
    }

    @objc func logPermissions() {
        let hid = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        let name = [kIOHIDAccessTypeGranted: "granted", kIOHIDAccessTypeDenied: "denied"][hid] ?? "unknown"
        log("PERM accessibility=\(AXIsProcessTrusted()) postEvent=\(CGPreflightPostEventAccess()) listenEvent=\(CGPreflightListenEventAccess()) hidListen=\(name)")
    }

    @objc func requestInputMonitoring() { log("request hidListen -> \(IOHIDRequestAccess(kIOHIDRequestTypeListenEvent))"); logPermissions() }
    @objc func requestPostEvent() { log("request postEvent -> \(CGRequestPostEventAccess())"); logPermissions() }

    @objc func toggleSeize(_ sender: NSButton) { buttons.setSeize(sender.state == .on) }

    @objc func toggleMotion(_ sender: NSButton) { motion.setEnabled(sender.state == .on) }
    @objc func markMotion(_ sender: NSButton) { motion.mark(sender.title) }

    @objc func testCursor() {
        logPermissions()
        guard let start = CGEvent(source: nil)?.location else { return }
        func move(_ p: CGPoint) {
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
        move(CGPoint(x: start.x + 40, y: start.y))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [log] in
            let now = CGEvent(source: nil)?.location ?? start
            log("CURSOR \(start) -> \(now): \(abs(now.x - start.x - 40) < 2 ? "moved, posting works" : "NOT moved as expected")")
            move(start)
        }
    }

    private func buildWindow() {
        let seize = NSButton(checkboxWithTitle: "4. Take the buttons from the system (seize)", target: self, action: #selector(toggleSeize))
        let row = NSStackView(views: [
            NSButton(title: "1. Allow input monitoring", target: self, action: #selector(requestInputMonitoring)),
            NSButton(title: "2. Allow control", target: self, action: #selector(requestPostEvent)),
            NSButton(title: "3. Test the cursor", target: self, action: #selector(testCursor)),
            seize,
        ])
        let marks = NSStackView(views: [motionSwitch, NSTextField(labelWithString: "Press before each step:")]
            + ["Still on the table", "Tilt", "Turn left and right", "Shake", "Press 15 times"].map {
                NSButton(title: $0, target: self, action: #selector(markMotion))
            })
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = log.view
        log.view.isEditable = false
        log.view.autoresizingMask = [.width]
        let stack = NSStackView(views: [row, marks, scroll])
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 520),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "ARemote Probe"
        window.contentView = stack
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
