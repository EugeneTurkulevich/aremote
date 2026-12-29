import AppKit
import ApplicationServices
import MenuModel
import os
import PointerEngine
import Profiles
import RemoteInput
import ServiceManagement

let logger = Logger(subsystem: "local.aremote", category: "app")

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let buttons = ButtonSource(), touch = TouchSource(), output = EventOutput()
    private let store = ProfileStore(), hud = HUD()
    private let screenMenu = ScreenMenu(), systemMenu = SystemMenu()
    private let keyboard = ScreenKeyboard(), highlight = CursorHighlight(), switcher = AppSwitcher(), cinema = CinemaMode(), zoom = ScreenZoom(), display = DisplaySleep()
    private var switchedAt = Date.distantPast   // a choice in the app list; the app becomes active a moment later
    private var menuOpenedAt = Date.distantPast, isDoublePress = false   // TV pressed twice
    /// In remote mode, swipes left and right (seeking in players) begin only at the top of the touchpad,
    /// so a thumb resting on it to press does not move the video.
    static let seekEdge = 0.75
    /// Swipes up and down: the left quarter changes the brightness, the right one does what the profile says,
    /// the middle nothing, so that pressing in the middle moves nothing.
    static let sideZone = 0.25
    /// In remote mode, and at the edges in the menu and the app list, a swipe counts only after the finger has
    /// rested this long, s: a brush in passing does nothing.
    static let swipeHold = 0.2

    enum Edge { case left, right }
    static func edge(_ x: Double) -> Edge? { x < sideZone ? .left : x > 1 - sideZone ? .right : nil }

    /// The menu and the app list: the middle moves at once, the edges change the brightness and the volume after a rest.
    private static func overlaySwipe(step: Double) -> SwipeEngine {
        SwipeEngine { x in edge(x) == nil ? (step, 0) : (7, swipeHold) }
    }
    private var isFullScreen = false   // the active app's full-screen window is in front
    private var isPlayerWindow = false   // its window in focus has no title, as a player's
    private let focus = FocusWatch()
    private var recentTouches: [[Touch]] = []   // the last 0.3 s as they came, hovering fingers too: for the log
    private var touchX: Double?   // where the finger is now, for a click
    private var stale = StaleContacts(), touchCount = 0   // a touch left behind by the remote, and how many it reports
    private var fingers = ClickFingers()   // on the touchpad now: a click with two is a right click, like on a Mac
    private var clickedButton = CGMouseButton.left   // released with the touchpad, whatever the fingers do meanwhile
    private var siriPressed: DispatchWorkItem?   // Siri released once, waiting for a second press
    private var touchpadOn = (UserDefaults.standard.object(forKey: "touchpadOn") ?? UserDefaults.standard.object(forKey: "touchpadAtStart")) as? Bool ?? true {
        didSet { UserDefaults.standard.set(touchpadOn, forKey: "touchpadOn") }
    }
    private var holds: [RemoteButton: DispatchWorkItem] = [:]   // buttons that are down, waiting for a long press
    private var reportedUpdate: [String] = []
    private var recent: [String] = []   // bundle IDs, the active app first
    private let sensors = MotionSensors()
    private let link = RemoteLink()
    private var air = AirMouse(), sensorsUntil = Date.distantPast, sensorsIdle: Timer?
    private let dot = CursorHighlight(dot: true)
    private var dial: Dial?   // while a volume button is held
    /// With the dial a press does nothing at first: it may be the start of a turn. A short one counts on release.
    private var pendingVolume: Action.MediaKey?
    private var tiltScroll = TiltScroll(), tiltSeek = App.makeTiltSeek(), crank = Crank(), seekRest = 0.0, hasSought = false
    private var tiltGestures = UserDefaults.standard.bool(forKey: "tiltGestures") {
        didSet { UserDefaults.standard.set(tiltGestures, forKey: "tiltGestures") }
    }
    private var airMouse = UserDefaults.standard.bool(forKey: "airMouse") {
        didSet { UserDefaults.standard.set(airMouse, forKey: "airMouse") }
    }
    private var engine = PointerEngine(), swipe = SwipeEngine(hold: App.swipeHold)
    private var flick = SwipeEngine(once: true)   // left and right in profiles with free swipes
    private var tap = TapEngine()   // at the edges, in the same profiles
    private var mode = Profile.Mode.trackpad
    private var profile = Profile.fallback
    private var chosenModes: [String: Profile.Mode] = [:]   // set by hand, kept per app and full screen until quit
    private var frontID = "", frontSite: String?
    private var lastButton = Date.distantPast
    private var item: NSStatusItem!
    private var repeatTimer: Timer?
    private var canPost = false
    private let macInput = MacInput()

    func applicationDidFinishLaunching(_: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "appletvremote.gen1", accessibilityDescription: "ARemote")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        engine.speed = UserDefaults.standard.object(forKey: "speed") as? Double ?? 1
        air.speed = engine.speed
        sensors.onLog = { logger.notice("\($0, privacy: .public)") }
        sensors.onReport = { [unowned self] in handleMotion($0, $1) }
        buttons.onLog = { logger.notice("\($0, privacy: .public)") }
        link.onLog = { logger.notice("\($0, privacy: .public)") }
        touch.onLog = { logger.notice("\($0, privacy: .public)") }
        buttons.onEvent = { [unowned self] in handle($0) }
        buttons.onRemoved = { [unowned self] in stopRepeat(); dial = nil; pendingVolume = nil; holds.values.forEach { $0.cancel() }; holds = [:]; switcher.cancel(); output.releaseAll() }
        touch.onFrame = { [unowned self] in handle($0) }
        systemMenu.perform = { [output] in output.perform($0, app: $1) }
        FullScreen.pressArrow = { [output] right in output.perform(Action(right ? "key:ctrl+right" : "key:ctrl+left")!, app: "") }
        systemMenu.keyboard = { [unowned self] in
            keyboard.open()
            swipe = SwipeEngine(step: 4.5)
        }
        switcher.onClose = { [unowned self] in stopRepeat(); resetGestures() }
        keyboard.onClose = { [unowned self] in stopRepeat(); resetGestures() }
        systemMenu.notify = { [hud] in hud.show($0, symbol: "macwindow") }
        systemMenu.recentApps = { [unowned self] in recent }
        screenMenu.build = { [systemMenu] in systemMenu.root() }
        screenMenu.help = { [unowned self] in
            RemoteHelp(profile: profile, mode: mode, touchpadOn: touchpadOn, zoomEverything: zoom.everything,
                       airMouse: airMouse, tiltGestures: tiltGestures)
        }
        screenMenu.onClose = { [unowned self] in stopRepeat(); resetGestures() }
        buttons.setSeize(true)
        buttons.start()
        touch.start()
        sensors.start()
        systemMenu.airMouse = { [unowned self] in airMouse }
        systemMenu.tiltGestures = { [unowned self] in tiltGestures }
        systemMenu.toggleTiltGestures = { [unowned self] in toggleTiltGestures() }
        systemMenu.toggleAirMouse = { [unowned self] in toggleAirMouse() }

        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appActivated),
                                                          name: NSWorkspace.didActivateApplicationNotification, object: nil)
        focus.onChange = { [unowned self] in focusChanged() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        activate(NSWorkspace.shared.frontmostApplication)

        let trusted = AXIsProcessTrusted()
        logger.notice("start trusted=\(trusted) post=\(CGPreflightPostEventAccess()) loginItem=\(SMAppService.mainApp.status.rawValue) language=\(interfaceLanguage, privacy: .public) path=\(Bundle.main.bundlePath, privacy: .public)")
        waitForPermission()
        display.start()
        systemMenu.turnDisplayOff = { [display] in display.turnOff() }
        cinema.start()
        zoom.isSuspended = { [unowned self] in screenMenu.isOpen || keyboard.isOpen || switcher.isOpen }
        zoom.isTrackpad = { [unowned self] in mode == .trackpad && touchpadOn }
        UserDefaults.standard.set(touchpadOn, forKey: "touchpadOn")
        UserDefaults.standard.removeObject(forKey: "touchpadAtStart")   // replaced by the last state
        output.willMove = { [zoom] in zoom.cursorWillMove(to: $0) }
        output.knownPosition = { [zoom] in zoom.position }
        zoom.repeatPosition = { [output] in _ = output.move(dx: 0, dy: 0) }
        zoom.start()
        // Somebody is back at the Mac itself: what helps from a sofa is in the way there. The next touch of the remote brings it back.
        macInput.onUse = { [highlight, zoom] in
            highlight.hideAtOnce()
            zoom.remoteLeft()
        }
    }

    func applicationWillTerminate(_: Notification) { cinema.stop(); zoom.stop(); switcher.cancel(); output.releaseAll(); sensors.stop() }

    private func handle(_ touches: [Touch]) {
        guard !display.isAsleep else { return }   // a light touch should not wake the display
        recentTouches = recentTouches.suffix(19) + [touches]
        // 3 = touch-down, 4 = touching. Other states are hovering or lifting.
        let touching = touches.filter { $0.state == 3 || $0.state == 4 }
            .map { PointerEngine.Contact(id: $0.id, x: Double($0.x), y: Double($0.y)) }
        if !touching.isEmpty { zoom.remoteUsed() }
        let time = touches.first?.timestamp ?? 0
        // A touch the remote goes on reporting after the finger has left would turn every move into a scroll.
        let wasStale = stale.dropped
        let contacts = stale.frame(touching, time: time)
        if stale.dropped != wasStale || (touching.count != touchCount && max(touching.count, touchCount) > 1) {
            // With the size of each: a touch the remote invents may differ from a finger in more than its stillness.
            let sizes = touches.map { String(format: "#%d state=%d size %.2f axes %.1f/%.1f", $0.id, $0.state, $0.size, $0.major, $0.minor) }
            logger.notice("touches: \(self.stale.description(touching), privacy: .public) | \(sizes.joined(separator: " "), privacy: .public)")
        }
        touchCount = touching.count
        touchX = contacts.count == 1 ? contacts[0].x : nil
        fingers.frame(contacts, time: time)
        let overlay = screenMenu.isOpen || keyboard.isOpen || switcher.isOpen
        guard touchpadOn || overlay else { return }   // the menu and the keyboard cannot do without it
        guard mode == .trackpad, !overlay else {
            let free = !overlay && profile.freeSwipes == true
            if !overlay { followTilt(contacts) }
            let flicked = flick.frame(contacts, time: time), swiped = swipe.frame(contacts, time: time)
            if free, let flicked, flicked == .left || flicked == .right { run(Profile.Input(flicked)) }
            // The remote does not report every press of the touchpad, so there a light tap at the edges is enough.
            if let x = tap.frame(contacts, time: time), free, let edge = Self.edge(x) {
                logger.notice("tap at \(x, format: .fixed(precision: 2), privacy: .public)")
                run(edge == .left ? .selectLeft : .selectRight)
            }
            guard let direction = swiped, !hasSought else { return }   // the thumb may slide while the hand tilts
            let vertical = direction == .up || direction == .down, up = direction == .up
            let edge = Self.edge(swipe.startX ?? 0.5)
            if keyboard.isOpen { moveKey(direction) }
            else if screenMenu.isOpen || switcher.isOpen, let edge {
                // The middle moves through the menu or the list, the edges change the brightness and the volume.
                if vertical { edge == .left ? changeBrightness(up ? 1 : -1) : output.media(up ? .volumeUp : .volumeDown) }
            }
            else if screenMenu.isOpen { screenMenu.handle(ScreenMenu.Input(direction)) }
            else if switcher.isOpen { if !vertical { switcher.move(forward: direction == .right) } }
            else if !vertical { if !free, (swipe.startY ?? 0) >= Self.seekEdge { run(Profile.Input(direction)) } }
            else if let edge { edge == .left ? changeBrightness(up ? 1 : -1) : run(Profile.Input(direction)) }
            return
        }
        if airMouse {
            if !contacts.isEmpty { keepSensorsOn() }
            let wasAiming = air.isAiming
            air.frame(contacts, time: ProcessInfo.processInfo.systemUptime)
            if air.isAiming { return }              // the turning of the remote moves the cursor now
            if wasAiming { engine.reset() }         // the finger slid or left: what it did meanwhile is not replayed
        }
        if tiltGestures {
            if contacts.count == 2 { keepSensorsOn() }
            let wasTilting = tiltScroll.isTilting
            tiltScroll.frame(contacts, time: ProcessInfo.processInfo.systemUptime)
            if tiltScroll.isTilting { return }
            if wasTilting { engine.reset() }
        }
        var position: CGPoint?
        switch engine.frame(contacts, time: time) {
        case let .move(dx, dy): position = output.move(dx: dx, dy: dy)
        case let .scroll(dx, dy): output.scroll(dx: dx, dy: dy)
        case nil: break
        }
        if !contacts.isEmpty { highlight.show(at: position ?? output.cursor) }
    }

    // MARK: air mouse and tilt gestures

    /// One finger resting at the top, the remote rolled to a side: key presses per second.
    private static func makeTiltSeek() -> TiltRate { TiltRate(.roll, fingers: 1, deadZone: 12, full: 50, slow: 1.5, fast: 12) }

    private var canTiltSeek: Bool { tiltGestures && profile.canTiltSeek }

    /// Remote mode: the dot on the slides, or seeking from the top of the touchpad.
    private func followTilt(_ contacts: [PointerEngine.Contact]) {
        let time = ProcessInfo.processInfo.systemUptime
        if contacts.isEmpty { hasSought = false }
        if airMouse, profile.pointer == true {
            if !contacts.isEmpty { keepSensorsOn() }
            air.frame(contacts, time: time)
        }
        guard canTiltSeek else { return }
        let atTop = contacts.count == 1 && (tiltSeek.isHeld || contacts[0].y >= Self.seekEdge)
        if contacts.count == 1 { keepSensorsOn() }
        tiltSeek.frame(atTop ? contacts : [], time: time)
        crank.frame(atTop ? [] : contacts, time: time)   // elsewhere the hand draws circles instead
    }

    private func handleMotion(_ report: Data, _ time: Double) {
        guard !display.isAsleep, let s = MotionSample(report, time: time) else { return }
        let attitude = AirMouse.Vector(s.x, s.y, s.z)
        if dial != nil {
            let steps = dial!.motion(attitude: attitude)
            if dial!.axis != nil { stopRepeat(); pendingVolume = nil }
            if dial!.axis == .pitch, steps != 0 { changeBrightness(steps) }
            else { for _ in 0..<abs(steps) { output.media(steps > 0 ? .volumeUp : .volumeDown) } }
            return
        }
        guard touchpadOn, !screenMenu.isOpen, !keyboard.isOpen, !switcher.isOpen else { return }
        let isPointing = mode == .remote && profile.pointer == true
        if airMouse, mode == .trackpad || isPointing {
            let d = air.motion(attitude: attitude, rate: .init(s.rateX, s.rateY, s.rateZ), time: s.time)
            if let d {
                zoom.remoteUsed()
                keepSensorsOn()
                let position = output.move(dx: d.dx, dy: d.dy)
                if !isPointing { highlight.show(at: position) }
                else { dot.show(at: position) }
            } else if isPointing, air.isAiming {
                dot.show(at: output.cursor)   // it stays while the hand holds still
            }
        }
        if tiltGestures, mode == .trackpad, let d = tiltScroll.motion(attitude: attitude, time: s.time) {
            zoom.remoteUsed()
            keepSensorsOn()
            output.scroll(dx: d.dx, dy: d.dy, asFinger: false)
        }
        guard mode == .remote, canTiltSeek else { return }
        let steps = crank.motion(attitude: attitude, rate: .init(s.rateX, s.rateY, s.rateZ), time: s.time)
        if crank.isTurning {
            keepSensorsOn()
            hasSought = true
            for _ in 0..<abs(steps) { run(steps > 0 ? .right : .left) }
        }
        if let presses = tiltSeek.motion(attitude: attitude, time: s.time) {
            keepSensorsOn()
            if !hasSought { seekRest = presses > 0 ? 1 : -1 }   // the first one at once
            hasSought = true
            seekRest += presses
            while abs(seekRest) >= 1 {
                run(seekRest > 0 ? .right : .left)
                seekRest -= seekRest > 0 ? 1 : -1
            }
        }
    }

    /// The sensors use up the remote's battery, so they stop when nothing has needed them for a while, s.
    private func keepSensorsOn(for time: Double = 30) {
        sensors.setEnabled(true)
        sensorsUntil = max(sensorsUntil, Date() + time)
        guard sensorsIdle == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [unowned self] _ in
            if Date() > sensorsUntil, dial == nil { stopSensors() }
        }
        RunLoop.main.add(t, forMode: .common)
        sensorsIdle = t
    }

    private func stopSensors() {
        sensorsIdle?.invalidate()
        sensorsIdle = nil
        sensorsUntil = .distantPast
        sensors.setEnabled(false)
    }

    @objc private func toggleAirMouse() {
        airMouse.toggle()
        air.reset()
        if !airMouse, !tiltGestures { stopSensors() }
        logger.notice("air mouse=\(self.airMouse)")
    }

    @objc private func toggleTiltGestures() {
        tiltGestures.toggle()
        dial = nil
        resetTilt()
        if !airMouse, !tiltGestures { stopSensors() }
        logger.notice("tilt gestures=\(self.tiltGestures)")
    }

    private func resetTilt() {
        tiltScroll.reset()
        tiltSeek.reset()
        crank.reset()
        hasSought = false
    }

    private func handle(_ e: ButtonEvent) {
        guard let button = RemoteButton(e) else { return }
        let down = e.value != 0
        if display.isAsleep {
            if down { display.wake() }   // this press only wakes: nobody sees yet what it would do
            return
        }
        lastButton = Date()
        if down { pendingVolume = nil }
        if !down, button == .volumeUp || button == .volumeDown { dial = nil }
        zoom.remoteUsed()
        logger.notice("button \(String(describing: button), privacy: .public) down=\(down) canPost=\(self.canPost)")
        if switcher.isOpen {
            holds.removeValue(forKey: button)?.cancel()
            stopRepeat()
            if button == .volumeUp || button == .volumeDown {
                if down { startRepeat { [switcher] in switcher.move(forward: button == .volumeUp) } }
                return
            }
            if button == .touchpad { swipe.clickChanged() }
            guard down, button != .siri else { return }
            if button == .touchpad || button == .playPause {
                switchedAt = Date()
                switcher.choose()
            } else {
                switcher.cancel()
            }
            return
        }
        if keyboard.isOpen, button == .siri {
            press(button, down, short: { [keyboard] in keyboard.switchLayout() }, long: { [keyboard] in keyboard.switchPlace() })
            return
        }
        if keyboard.isOpen, button != .volumeUp, button != .volumeDown {
            holds.removeValue(forKey: button)?.cancel()
            handleKeyboard(button, down)
            return
        }
        if screenMenu.isOpen, button == .volumeUp || button == .volumeDown {
            stopRepeat()
            if down { startRepeat { [screenMenu] in screenMenu.handle(button == .volumeUp ? .up : .down) } }
            return
        }
        if screenMenu.isOpen, [.touchpad, .playPause, .menu, .siri].contains(button) {
            holds.removeValue(forKey: button)?.cancel()
            if button == .touchpad { swipe.clickChanged() }
            if down, button != .siri { screenMenu.handle(button == .menu ? .back : .enter) }
            return
        }
        switch button {
        case .touchpad where !touchpadOn: break
        case .touchpad where mode == .trackpad:
            if down {
                clickedButton = fingers.isTwoFingers ? .right : .left
                logger.notice("click \(self.clickedButton == .right ? "right" : "left", privacy: .public): \(self.fingers.description, privacy: .public)")
            }
            click(clickedButton, down)
        case .touchpad:
            swipe.clickChanged()
            air.clickChanged()
            tiltSeek.reset()
            crank.reset()
            flick.clickChanged()
            tap.clickChanged()
            // In players a click at the edges skips back or ahead.
            let edge = touchX.flatMap(Self.edge)
            logTouches(down)
            if down { run(edge == .left ? .selectLeft : edge == .right ? .selectRight : .select) }
        case .menu:
            press(button, down, short: { [unowned self] in run(.menu) }, long: { [unowned self] in
                output.releaseAll()
                switcher.open()
                swipe = Self.overlaySwipe(step: 5.5)
            })
        case .playPause:
            press(button, down, short: { [unowned self] in run(.playPause) }, long: { [unowned self] in run(.fullScreen) })
        case .siri:
            // A quick second press enlarges everything instead; the mode waits that long to change.
            press(button, down, short: { [unowned self] in
                if let first = siriPressed {
                    first.cancel()
                    siriPressed = nil
                    toggleZoomEverything()
                    return
                }
                let change = DispatchWorkItem { [unowned self] in
                    siriPressed = nil
                    toggleMode()
                }
                siriPressed = change
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: change)
            }, long: { [unowned self] in toggleTouchpad() })
        case .tv:
            // The menu opens at once; a quick second press hides it again and goes to the previous app.
            if down { isDoublePress = Date().timeIntervalSince(menuOpenedAt) < 0.4 }
            press(button, down, short: { [unowned self] in
                output.releaseAll()
                menuOpenedAt = .distantPast
                if isDoublePress {
                    screenMenu.close()
                    openPreviousApp()
                    return
                }
                screenMenu.toggle()
                if screenMenu.isOpen {
                    swipe = Self.overlaySwipe(step: 4.5)
                    menuOpenedAt = Date()
                }
            }, long: { [unowned self] in
                screenMenu.close()
                MissionControl.open()
            })
        case .volumeUp, .volumeDown:
            if MissionControl.isOpen {
                stopRepeat()
                if down { FullScreen.pressArrow(button == .volumeUp) }   // one Space per press
            } else {
                volume(button == .volumeUp ? .volumeUp : .volumeDown, down)
            }
        }
    }

    /// What the touchpad saw around a click, to tell a finger that presses from a hand that only holds the remote.
    private func logTouches(_ down: Bool) {
        let ids = Set(recentTouches.joined().map(\.id)).sorted()
        let text = ids.map { id in
            let all = recentTouches.compactMap { $0.first { $0.id == id } }, t = all[all.count - 1]
            return String(format: "#%d state=%d (%.2f,%.2f) axes %.1f/%.1f, age %d frames, size ", id, t.state, t.x, t.y, t.major, t.minor, all.count)
                + all.enumerated().filter { ($0.offset - all.count + 1) % 3 == 0 }.map { String(format: "%.2f", $0.element.size) }.joined(separator: " ")
        }.joined(separator: " | ")
        logger.notice("click \(down ? "down" : "up", privacy: .public): \(text, privacy: .public)")
    }

    private func run(_ input: Profile.Input) {
        let action = profile.action(input, in: mode)
        logger.notice("action \(input.rawValue, privacy: .public) -> \(action.text, privacy: .public) for \(self.frontID, privacy: .public)")
        output.perform(action, app: frontID)
    }

    /// The short action runs on release, the long one after half a second, without waiting for the release.
    private func press(_ button: RemoteButton, _ down: Bool, short: () -> Void, long: @escaping () -> Void) {
        let waiting = holds.removeValue(forKey: button)
        waiting?.cancel()
        guard down else {
            if waiting != nil { short() }
            return
        }
        let hold = DispatchWorkItem { [unowned self] in
            holds[button] = nil
            logger.notice("long press \(String(describing: button), privacy: .public)")
            long()
        }
        holds[button] = hold
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: hold)
    }

    private func openPreviousApp() {
        for id in recent.dropFirst() {
            let app = NSWorkspace.shared.runningApplications.first { $0.appID == id && $0.activationPolicy == .regular }
            if let app { bringForward(app); return }
        }
        hud.show(tr("No previous app"), symbol: "arrow.uturn.backward")
    }

    // MARK: on-screen keyboard

    private func moveKey(_ d: SwipeEngine.Direction) {
        stopRepeat()
        switch d {
        case .up: keyboard.move(dx: 0, dy: -1)
        case .down: keyboard.move(dx: 0, dy: 1)
        case .left: keyboard.move(dx: -1, dy: 0)
        case .right: keyboard.move(dx: 1, dy: 0)
        }
    }

    private func handleKeyboard(_ button: RemoteButton, _ down: Bool) {
        if button == .touchpad { swipe.clickChanged() }
        guard down else { stopRepeat(); return }
        switch button {
        case .touchpad, .playPause:
            func hold(_ key: String) { startRepeat { [output] in output.perform(Action("key:" + key)!, app: "") } }
            switch keyboard.press() {
            case .none: break
            case let .type(text): output.type(text)
            case .delete: hold("delete")
            case .left: hold("left")
            case .right: hold("right")
            case .enter:
                output.perform(Action("key:return")!, app: "")
                keyboard.close()
            }
        default: keyboard.close()
        }
    }

    // MARK: touchpad on and off

    @objc private func toggleTouchpad() {
        touchpadOn.toggle()
        output.releaseAll()
        highlight.hide()
        resetGestures()
        logger.notice("touchpad on=\(self.touchpadOn)")
        hud.show(touchpadOn ? tr("Touchpad on") : tr("Touchpad off"), symbol: touchpadOn ? "hand.point.up.left" : "hand.raised.slash")
    }

    private func addChoices(_ title: String, to menu: NSMenu, _ options: [(String, Double)], current: Double, action: Selector) {
        let choices = NSMenu()
        for (name, value) in options {
            let i = choices.addItem(withTitle: name, action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = value
            i.state = value == current ? .on : .off
        }
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = choices
    }

    @objc private func setZoom(_ sender: NSMenuItem) { zoom.level = sender.representedObject as? Double ?? 0 }

    @objc private func toggleZoomEverything() {
        zoom.everything.toggle()
        if zoom.everything, zoom.level == 0 { zoom.level = 1.5 }   // turned off in the menu: asking for it again turns it on
        logger.notice("zoom everything=\(self.zoom.everything)")
        hud.show(zoom.everything ? tr("Zoom: everything") : tr("Zoom: dialogs and menus"),
                 symbol: zoom.everything ? "plus.magnifyingglass" : "minus.magnifyingglass")
    }

    @objc private func toggleCinema() { cinema.enabled.toggle() }
    @objc private func toggleHighlight() { highlight.enabled.toggle() }

    private func resetGestures() {
        flick = SwipeEngine(once: true)
        tap = TapEngine()
        swipe = SwipeEngine(hold: Self.swipeHold)   // the menu, the keyboard and the app list make their own
        engine.reset()
        air.reset()
        resetTilt()
    }

    // MARK: modes and profiles

    @objc private func appActivated(_ n: Notification) {
        activate(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }

    private func activate(_ app: NSRunningApplication?) {
        guard let id = app?.appID, app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        frontID = id
        frontSite = app?.bundleURL.flatMap(WebApp.site)
        recent = [id] + recent.filter { $0 != id }
        applyProfile()
        // Like the menu, the app list should lead to the full-screen window when there is one.
        if let app, Date().timeIntervalSince(switchedAt) < 1 {
            switchedAt = .distantPast
            showFullScreen(app)
        }
    }

    private func applyProfile() {
        profile = store.profile(for: frontID, site: frontSite)
        if !store.updated.isEmpty, store.updated != reportedUpdate {
            reportedUpdate = store.updated
            logger.notice("profiles brought up to date: \(self.reportedUpdate, privacy: .public)")
        }
        // Only where it matters: asking an app about its windows can take a moment.
        focus.watch(profile.playerWindowMode == nil ? nil : NSWorkspace.shared.frontmostApplication?.processIdentifier)
        isFullScreen = Self.fullScreenInFront()
        isPlayerWindow = playerWindowInFront()
        setMode(chosenModes[modeKey] ?? profile.mode(fullScreen: isFullScreen, playerWindow: isPlayerWindow))
    }

    /// A mode chosen by hand belongs to the app in a window, in a player's window, or on the whole screen.
    private var modeKey: String { frontID + (isFullScreen ? " full screen" : isPlayerWindow ? " player" : "") }

    private func playerWindowInFront() -> Bool {
        guard profile.playerWindowMode != nil, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
        return FullScreen.untitledWindowInFocus(of: pid)
    }

    /// A film opened in its own window, or that window closed.
    private func focusChanged() {
        updateWindows()
        // The app may report the new window a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.updateWindows() }
    }

    private func updateWindows() {
        let player = playerWindowInFront()
        guard player != isPlayerWindow else { return }
        isPlayerWindow = player
        logger.notice("player window \(player) for \(self.frontID, privacy: .public)")
        setMode(chosenModes[modeKey] ?? profile.mode(fullScreen: isFullScreen, playerWindow: player))
    }

    private static func fullScreenInFront() -> Bool {
        NSWorkspace.shared.frontmostApplication.map { FullScreen.isShowing($0.processIdentifier) } ?? false
    }

    /// However the app went to full screen or out of it: a key, a double click, the remote.
    @objc private func spaceChanged() {
        updateFullScreen()
        // The notification may come before the Space itself has changed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.updateFullScreen() }
    }

    private func updateFullScreen() {
        let now = Self.fullScreenInFront()
        guard now != isFullScreen else { return }
        isFullScreen = now
        logger.notice("full screen \(now) for \(self.frontID, privacy: .public)")
        setMode(chosenModes[modeKey] ?? profile.mode(fullScreen: now, playerWindow: isPlayerWindow))
    }

    private func toggleMode() {
        let new: Profile.Mode = mode == .trackpad ? .remote : .trackpad
        chosenModes[modeKey] = new
        setMode(new)
    }

    private func setMode(_ new: Profile.Mode) {
        guard new != mode else { return }
        output.releaseAll()
        mode = new
        if !screenMenu.isOpen { resetGestures() }
        logger.notice("mode \(new.rawValue, privacy: .public), profile \(self.profile.name, privacy: .public)")
        // Stay quiet when apps are switched without the remote in hand.
        if Date().timeIntervalSince(lastButton) < 300 {
            hud.show(new == .trackpad ? tr("Trackpad") : tr("Remote: %@", tr(profile.name)),
                     symbol: new == .trackpad ? "cursorarrow" : "appletvremote.gen1")
        }
    }

    /// Of the display with the cursor; most external ones cannot be changed.
    private func changeBrightness(_ steps: Int) {
        guard let display = activeScreen()?.displayID, Brightness.value(of: display) != nil else {
            hud.show(tr("The brightness of this display cannot be changed"), symbol: "sun.max")
            return
        }
        Brightness.change(of: display, by: steps)
        let value = Brightness.value(of: display) ?? 0
        hud.show(tr("Brightness: %@", "\(Int((value * 100).rounded()))%"), symbol: "sun.max")
    }

    private func click(_ button: CGMouseButton, _ down: Bool) {
        engine.clickChanged()
        air.clickChanged()
        tiltScroll.reset()
        down ? output.press(button) : output.release(button)
    }

    private func volume(_ key: Action.MediaKey, _ down: Bool) {
        stopRepeat()
        guard down else {
            if let pending = pendingVolume { output.media(pending) }
            pendingVolume = nil
            return
        }
        guard tiltGestures else {
            startRepeat { [output] in output.media(key) }
            return
        }
        dial = Dial()
        pendingVolume = key
        keepSensorsOn(for: 5)
        // The repeat waits longer: the hand needs a moment to start turning.
        startRepeat(after: 0.8, atOnce: false) { [unowned self] in
            pendingVolume = nil
            output.media(key)
        }
    }

    private func startRepeat(after delay: Double = 0.4, atOnce: Bool = true, _ action: @escaping () -> Void) {
        stopRepeat()
        if atOnce { action() }
        let t = Timer(fire: Date() + delay, interval: 0.1, repeats: true) { _ in action() }
        RunLoop.main.add(t, forMode: .common)
        repeatTimer = t
    }

    private func stopRepeat() { repeatTimer?.invalidate(); repeatTimer = nil }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if store.reloadIfChanged() { applyProfile() }
        menu.removeAllItems()
        func info(_ s: String) { menu.addItem(withTitle: s, action: nil, keyEquivalent: "") }
        switch buttons.status {
        case .disconnected: info(tr("The remote is asleep: press any button"))
        case .busy: info(tr("Another app is using the remote"))
        case .ready: info(tr("The remote is connected"))
        }
        if buttons.status != .disconnected {
            menu.addItem(withTitle: tr("Reconnect the remote"), action: #selector(reconnectRemote), keyEquivalent: "").target = self
        }
        if !canPost {
            menu.addItem(withTitle: tr("Allow control of the Mac…"), action: #selector(requestPermission), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        info(tr("Profile: %@", tr(profile.name)))
        for (title, value) in [(tr("Mode: trackpad"), Profile.Mode.trackpad), (tr("Mode: remote"), .remote)] {
            let i = menu.addItem(withTitle: title, action: #selector(chooseMode), keyEquivalent: "")
            i.target = self
            i.representedObject = value.rawValue
            i.state = mode == value ? .on : .off
        }
        if let error = store.error { info(tr("Error in profiles.json: %@", error)) }
        menu.addItem(withTitle: tr("Edit profiles…"), action: #selector(editProfiles), keyEquivalent: "").target = self
        menu.addItem(.separator())
        addChoices(tr("Cursor speed"), to: menu, [(tr("Slow"), 0.6), (tr("Normal"), 1), (tr("Fast"), 1.6)],
                   current: engine.speed, action: #selector(setSpeed))
        addChoices(tr("Zoom dialogs and menus"), to: menu, [(tr("Off"), 0)] + ScreenZoom.levels.map { ($0.formatted() + "×", $0) },
                   current: zoom.level, action: #selector(setZoom))
        menu.addItem(.separator())
        for (title, on, action) in [(tr("Remote touchpad"), touchpadOn, #selector(toggleTouchpad)),
                                    (tr("Air mouse"), airMouse, #selector(toggleAirMouse)),
                                    (tr("Tilt gestures"), tiltGestures, #selector(toggleTiltGestures)),
                                    (tr("Zoom everything in trackpad mode"), zoom.everything, #selector(toggleZoomEverything)),
                                    (tr("Cursor spotlight"), highlight.enabled, #selector(toggleHighlight)),
                                    (tr("Cinema mode for full-screen video"), cinema.enabled, #selector(toggleCinema))] {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
        }
        menu.addItem(.separator())
        addLoginItem(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: tr("Quit"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func chooseMode(_ sender: NSMenuItem) {
        guard let new = (sender.representedObject as? String).flatMap(Profile.Mode.init) else { return }
        chosenModes[modeKey] = new
        setMode(new)
    }

    /// For a touchpad that reports touches nobody made: `StaleContacts` only hides them.
    @objc private func reconnectRemote() {
        hud.show(tr("Reconnecting the remote…"), symbol: "arrow.triangle.2.circlepath")
        link.reconnect { [hud] outcome in
            switch outcome {
            // In a hand it is back in a few seconds; lying untouched it waits for a button, as after sleep.
            case .dropped: hud.show(tr("The remote is asleep: press any button"), symbol: "arrow.triangle.2.circlepath")
            case .denied: hud.show(tr("Allow Bluetooth for ARemote in System Settings"), symbol: "exclamationmark.triangle")
            case .notConnected, .failed: hud.show(tr("The remote could not be reconnected"), symbol: "exclamationmark.triangle")
            }
        }
    }

    @objc private func editProfiles() {
        do { NSWorkspace.shared.open(try store.fileForEditing()) } catch {
            logger.error("profiles: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: start at login

    /// macOS remembers the path of the copy that registers, so only an installed copy may do it.
    private var isInstalled: Bool {
        Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent == "Applications"
    }

    private func addLoginItem(to menu: NSMenu) {
        guard isInstalled else {
            menu.addItem(withTitle: tr("Open at login: install the app first"), action: nil, keyEquivalent: "")
            return
        }
        let status = SMAppService.mainApp.status
        let title = status == .requiresApproval ? tr("Open at login: confirm in System Settings…") : tr("Open at login")
        let i = menu.addItem(withTitle: title, action: #selector(toggleLoginItem), keyEquivalent: "")
        i.target = self
        i.state = status == .enabled ? .on : .off
    }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            logger.error("login item: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            NSApp.activate()
            alert.runModal()
        }
        logger.notice("login item status=\(service.status.rawValue)")
    }

    @objc private func setSpeed(_ sender: NSMenuItem) {
        engine.speed = sender.representedObject as! Double
        air.speed = engine.speed
        UserDefaults.standard.set(engine.speed, forKey: "speed")
    }

    /// macOS drops events silently without permission, so check that the cursor really moves.
    private func waitForPermission() {
        output.checkPosting { [weak self] works in
            guard let self else { return }
            if works {
                canPost = true
                if !macInput.start() { logger.error("cannot notice the Mac's own keyboard and trackpad") }
                logger.notice("posting works, trusted=\(AXIsProcessTrusted()) post=\(CGPreflightPostEventAccess())")
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.waitForPermission() }
            }
        }
    }

    @objc private func requestPermission() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
    }
}

private extension Profile.Input {
    init(_ d: SwipeEngine.Direction) {
        switch d {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        }
    }
}

private extension ScreenMenu.Input {
    init(_ d: SwipeEngine.Direction) {
        switch d {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        }
    }
}

// Before anything takes the remote: a second copy only draws and quits.
if let path = UserDefaults.standard.string(forKey: "renderHelp") {
    MainActor.assumeIsolated { renderHelp(to: path) }
    exit(0)
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
