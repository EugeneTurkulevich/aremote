import AppKit
import MenuModel
import Profiles
import SwiftUI

/// What each button of the remote does, in both modes, for the picture beside the on-screen menu.
struct RemoteHelp {
    enum Part { case surface, click, motion, menu, tv, siri, playPause, volume }
    enum Variant { case press, twice, hold }

    struct Line: Hashable {
        var mode: Profile.Mode? = nil   // nil: the same in both modes
        var variant = Variant.press
        var text: String
    }

    let mode: Profile.Mode
    let profile: String
    let freeSwipes: Bool
    private(set) var lines: [Part: [Line]]

    init(profile: Profile, mode: Profile.Mode, touchpadOn: Bool, zoomEverything: Bool, airMouse: Bool, tiltGestures: Bool) {
        self.mode = mode
        self.profile = tr(profile.name)
        let free = profile.freeSwipes == true
        freeSwipes = free
        func action(_ input: Profile.Input) -> String { Self.describe(profile.action(input)) }
        let off = touchpadOn ? [] : [Line(text: tr("Turned off: hold Siri to turn it on"))]
        // Moving the remote itself: only what is turned on.
        var motion: [Line] = []
        if touchpadOn {
            if airMouse { motion.append(Line(mode: .trackpad, text: tr("Rest a finger and turn the remote: cursor"))) }
            if tiltGestures { motion.append(Line(mode: .trackpad, text: tr("Rest two fingers, tilt any way: scroll"))) }
            if airMouse, profile.pointer == true { motion.append(Line(mode: .remote, text: tr("Rest a finger and turn the remote: pointer"))) }
            if tiltGestures, profile.canTiltSeek {
                let keys = Self.pair(profile, .left, .right)
                motion.append(Line(mode: .remote, text: tr("Rest a finger at the top, roll to a side: %@", keys)))
                motion.append(Line(mode: .remote, text: tr("Rest a finger lower, draw circles: %@", keys)))
            }
        }
        lines = [
            .motion: motion,
            .surface: off + [
                Line(mode: .trackpad, text: tr("One finger: cursor, two fingers: scroll")),
                Line(mode: .remote, text: free ? tr("Swipes up and down: rest the finger for a moment first") : tr("Swipes: rest the finger for a moment first")),
                Line(mode: .remote, text: tr("Swipe up or down at the left edge: brightness")),
                Line(mode: .remote, text: tr("Swipe up or down at the right edge: %@", Self.pair(profile, .up, .down))),
                Line(mode: .remote, text: free ? tr("Swipe left or right anywhere: %@", Self.pair(profile, .left, .right))
                     : tr("Swipe left or right from the top edge: %@", Self.pair(profile, .left, .right))),
                Line(text: tr("In the menu and the app list: the middle moves, the edges change brightness and volume")),
            ],
            .click: off + [
                Line(mode: .trackpad, text: tr("Click; press and move to drag")),
                Line(mode: .trackpad, text: tr("With two fingers: right click")),
                Line(mode: .remote, text: action(.select)),
            ] + (profile.action(.selectLeft) == profile.action(.select) && profile.action(.selectRight) == profile.action(.select) ? [] : [
                Line(mode: .remote, text: tr("At the left edge: %@", action(.selectLeft))),
                Line(mode: .remote, text: tr("At the right edge: %@", action(.selectRight))),
            ]) + (free ? [Line(mode: .remote, text: tr("At the edges a light tap is enough"))] : []) + [
                Line(text: tr("In the menu and the app list: select")),
            ],
            .menu: [
            ] + Self.byMode(profile, .menu) + [
                Line(variant: .hold, text: tr("List of open apps")),
            ],
            .tv: [
                Line(text: tr("This menu")),
                Line(variant: .twice, text: tr("Previous app")),
                Line(variant: .hold, text: "Mission Control"),
            ],
            .siri: [
                Line(text: tr("Trackpad or remote mode")),
            ] + (profile.playerWindowMode != nil ? [
                Line(text: tr("This app: %@ in the library, %@ while a film plays",
                              Self.name(profile.mode), Self.name(profile.mode(fullScreen: false, playerWindow: true)))),
            ] : profile.mode(fullScreen: true) == profile.mode ? [] : [
                Line(text: tr("This app: %@ in a window, %@ on the full screen", Self.name(profile.mode), Self.name(profile.mode(fullScreen: true)))),
            ]) + [
                Line(variant: .twice, text: zoomEverything ? tr("Zoom only dialogs and menus") : tr("Zoom everything")),
                Line(variant: .hold, text: touchpadOn ? tr("Turn the touchpad off") : tr("Turn the touchpad on")),
            ],
            .playPause: Self.byMode(profile, .playPause) + [
                Line(variant: .hold, text: action(.fullScreen)),
                Line(text: tr("In the menu and the app list: select")),
            ],
            .volume: [
                Line(text: tr("Louder or quieter; hold to repeat")),
            ] + (tiltGestures ? [
                Line(variant: .hold, text: tr("and roll the remote: volume")),
                Line(variant: .hold, text: tr("and nose ↑ or ↓: brightness")),
            ] : []) + [
                Line(text: tr("In the menu and the app list: move")),
                Line(text: tr("In Mission Control: switch Spaces")),
            ],
        ]
    }

    /// On a narrow screen the texts wrap, and with the gestures they no longer fit: the other mode is left out there.
    func fitted(to width: Double) -> RemoteHelp {
        guard width < 900, lines[.motion]?.isEmpty == false else { return self }
        var short = self
        short.lines = lines.mapValues { $0.filter { $0.mode == nil || $0.mode == mode } }
        return short
    }

    private static func name(_ mode: Profile.Mode) -> String { mode == .trackpad ? tr("trackpad") : tr("remote") }

    /// One line when both modes do the same, one for each mode otherwise.
    private static func byMode(_ p: Profile, _ input: Profile.Input) -> [Line] {
        let (trackpad, remote) = (p.action(input, in: .trackpad), p.action(input, in: .remote))
        return trackpad == remote ? [Line(text: describe(remote))]
            : [Line(mode: .trackpad, text: describe(trackpad)), Line(mode: .remote, text: describe(remote))]
    }

    /// Two swipes in one line; plain arrows stay arrows.
    private static func pair(_ p: Profile, _ a: Profile.Input, _ b: Profile.Input) -> String {
        let (x, y) = (p.action(a), p.action(b))
        if case let .key(k1, m1) = x, case let .key(k2, m2) = y, m1.isEmpty, m2.isEmpty, k1.name == a.rawValue, k2.name == b.rawValue {
            return tr("arrow keys %@", glyph(k1.name) + "\u{A0}" + glyph(k2.name))   // kept on one line
        }
        return describe(x) + " / " + describe(y)
    }

    /// Keys are shown as keys: what an app does with them is up to the app.
    static func describe(_ action: Action) -> String {
        switch action {
        case .none: return tr("nothing")
        case .click: return tr("click")
        case .closePlayer: return tr("close the player window, Esc elsewhere")
        case .fullScreen: return tr("full screen")
        case .leaveFullScreen: return tr("back and out of the full screen")
        case .music: return tr("play or pause the music; Return when there is none")
        case let .media(key), let .player(key):
            switch key {
            case .volumeUp: return tr("louder")
            case .volumeDown: return tr("quieter")
            case .playPause: return tr("play or pause")
            case .next: return tr("next track")
            case .previous: return tr("previous track")
            }
        case let .key(key, modifiers):
            if key.name == "[", modifiers == [.cmd] { return tr("back (⌘[)") }   // the same in every browser
            let symbols: [(Action.Modifier, String)] = [(.ctrl, "⌃"), (.alt, "⌥"), (.shift, "⇧"), (.cmd, "⌘")]
            return tr("key %@", symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + glyph(key.name))
        }
    }

    private static func glyph(_ name: String) -> String {
        switch name {
        case "up": "↑"
        case "down": "↓"
        case "left": "←"
        case "right": "→"
        case "space": tr("space")
        case "return": "↩"
        case "escape": "Esc"
        case "delete": "⌫"
        case "tab": "⇥"
        case "home": "Home"
        case "end": "End"
        case "pageup": "Page Up"
        case "pagedown": "Page Down"
        default: name.uppercased()
        }
    }
}

/// A drawn Siri Remote (A1962) with what each button does written beside it.
struct RemoteHelpView: View {
    let help: RemoteHelp
    private let seekEdge = App.seekEdge, sideZone = App.sideZone

    private static let header = 70.0, gap = 40.0, side = 32.0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let height = min(h - Self.header - 30, 760, w * 0.2 / 0.31), width = height * 0.31
            let top = Self.header + (h - Self.header - 30 - height) / 2
            let cx = w / 2, d = width * 0.34
            let lx = cx - width * 0.22, rx = cx + width * 0.22
            let rows = [0.45, 0.61, 0.77].map { top + height * $0 }
            let touchHeight = height * 0.36, touchY = top + height * 0.17
            let leftEdge = cx - width / 2 - Self.gap, rightEdge = cx + width / 2 + Self.gap
            let labelWidth = max(100, leftEdge - Self.side - 12)
            let font = labelWidth < 320 ? 17.0 : 19.0
            let left: [(RemoteHelp.Part, String, CGPoint)] = [
                (.surface, tr("Touchpad"), CGPoint(x: cx - width * 0.25, y: touchY)),
                (.menu, "Menu", CGPoint(x: lx, y: rows[0])),
                (.siri, "Siri", CGPoint(x: lx, y: rows[1])),
                (.playPause, "Play/Pause", CGPoint(x: lx, y: rows[2])),
            ]
            let right: [(RemoteHelp.Part, String, CGPoint)] = [
                (.click, tr("Touchpad click"), CGPoint(x: cx + width * 0.25, y: touchY)),
                (.motion, tr("Moving the remote"), CGPoint(x: cx + width * 0.1, y: top + height * 0.29)),
                (.tv, "TV", CGPoint(x: rx, y: rows[0])),
                (.volume, tr("Volume"), CGPoint(x: rx, y: (rows[1] + rows[2]) / 2)),
            ].filter { help.lines[$0.0]?.isEmpty == false }
            // Opposite its button where there is room, moved apart where labels would overlap.
            let leftY = Self.spread(left.map { ($0.2.y, measure($0.0, labelWidth, font)) }, from: Self.header + 6, to: h - 12)
            let rightY = Self.spread(right.map { ($0.2.y, measure($0.0, labelWidth, font)) }, from: Self.header + 6, to: h - 12)
            ZStack {
                header.frame(width: w, height: Self.header).position(x: w / 2, y: Self.header / 2)

                RoundedRectangle(cornerRadius: width * 0.3).fill(Color(white: 0.12))
                    .overlay(RoundedRectangle(cornerRadius: width * 0.3).stroke(.white.opacity(0.3), lineWidth: 1.5))
                    .frame(width: width, height: height).position(x: cx, y: top + height / 2)
                UnevenRoundedRectangle(topLeadingRadius: width * 0.3, topTrailingRadius: width * 0.3).fill(Color(white: 0.21))
                    .frame(width: width, height: touchHeight).position(x: cx, y: top + touchHeight / 2)
                // Swipes left and right count only here in remote mode, unless the profile takes them anywhere.
                let seekHeight = touchHeight * (help.freeSwipes ? 1 : 1 - seekEdge)
                UnevenRoundedRectangle(topLeadingRadius: width * 0.3, topTrailingRadius: width * 0.3)
                    .fill(Color.accentColor.opacity(help.mode == .remote ? 0.4 : 0.18))
                    .frame(width: width, height: seekHeight).position(x: cx, y: top + seekHeight / 2)
                Image(systemName: "arrow.left.and.right").font(.system(size: width * 0.11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    .position(x: cx, y: top + touchHeight * (1 - seekEdge) / 2)
                // Swipes up and down: brightness at the left edge, the profile at the right one.
                ForEach([(false, "sun.max.fill"), (true, "arrow.up.and.down")], id: \.0) { right, symbol in
                    let zoneWidth = width * sideZone, zoneHeight = touchHeight * seekEdge
                    let x = right ? cx + width / 2 - zoneWidth / 2 : cx - width / 2 + zoneWidth / 2
                    Rectangle().fill(Color.accentColor.opacity(help.mode == .remote ? 0.28 : 0.12))
                        .frame(width: zoneWidth, height: zoneHeight).position(x: x, y: top + touchHeight - zoneHeight / 2)
                    Image(systemName: symbol).font(.system(size: width * 0.09, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                        .position(x: x, y: top + touchHeight - zoneHeight / 2)
                }

                ForEach(left.indices, id: \.self) { leader(from: left[$0].2, edge: leftEdge, to: leftY[$0]) }
                ForEach(right.indices, id: \.self) { leader(from: right[$0].2, edge: rightEdge, to: rightY[$0]) }

                button(Text("MENU").font(.system(size: d * 0.2, weight: .bold)), d).position(x: lx, y: rows[0])
                button(Image(systemName: "tv").font(.system(size: d * 0.32)), d).position(x: rx, y: rows[0])
                button(Image(systemName: "mic.fill").font(.system(size: d * 0.32)), d).position(x: lx, y: rows[1])
                button(Image(systemName: "playpause.fill").font(.system(size: d * 0.3)), d).position(x: lx, y: rows[2])
                Capsule().fill(Color(white: 0.27)).frame(width: d, height: rows[2] - rows[1] + d)
                    .overlay(VStack {
                        Image(systemName: "plus")
                        Spacer()
                        Image(systemName: "minus")
                    }.font(.system(size: d * 0.3, weight: .semibold)).padding(.vertical, d * 0.3))
                    .position(x: rx, y: (rows[1] + rows[2]) / 2)

                ForEach(left.indices, id: \.self) {
                    label(left[$0].0, left[$0].1, leading: false, labelWidth, font).position(x: leftEdge - 12 - labelWidth / 2, y: leftY[$0])
                }
                ForEach(right.indices, id: \.self) {
                    label(right[$0].0, right[$0].1, leading: true, labelWidth, font).position(x: rightEdge + 12 + labelWidth / 2, y: rightY[$0])
                }
            }
            .frame(width: w, height: h)
        }
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(tr("Buttons of the remote")).font(.system(size: 24, weight: .semibold))
            Spacer()
            chip("cursorarrow", tr("Trackpad"), on: help.mode == .trackpad)
            chip("appletvremote.gen4", tr("Remote: %@", help.profile), on: help.mode == .remote)
        }
        .padding(.horizontal, Self.side)
    }

    private func chip(_ symbol: String, _ title: String, on: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(title)
        }
        .font(.system(size: 18, weight: on ? .semibold : .regular))
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(Capsule().fill(on ? Color.accentColor : .white.opacity(0.1)))
        .opacity(on ? 1 : 0.6)
    }

    private func button(_ glyph: some View, _ d: Double) -> some View {
        Circle().fill(Color(white: 0.27)).frame(width: d, height: d).overlay(glyph)
    }

    /// Centers of labels in a column: each as close to `ideal` as the others allow.
    static func spread(_ items: [(ideal: Double, height: Double)], from top: Double, to bottom: Double, gap: Double = 16) -> [Double] {
        var tops = items.map { $0.ideal - $0.height / 2 }
        for i in tops.indices { tops[i] = max(tops[i], i == 0 ? top : tops[i - 1] + items[i - 1].height + gap) }
        for i in tops.indices.reversed() {
            tops[i] = min(tops[i], (i == tops.count - 1 ? bottom : tops[i + 1] - gap) - items[i].height)
        }
        return tops.indices.map { tops[$0] + items[$0].height / 2 }
    }

    /// The height a label will take, without laying it out.
    private func measure(_ part: RemoteHelp.Part, _ width: Double, _ font: Double) -> Double {
        var total = Self.size("M", 16, .semibold).height
        for line in help.lines[part] ?? [] {
            total += 4 + (Self.stacks(line, width, font)
                ? 22 + 2 + Self.size(line.text, font, .regular, width: width).height.rounded(.up)
                : max(20, Self.size(line.text, font, .regular, width: Self.room(line, width)).height.rounded(.up)))
        }
        return total
    }

    private static func size(_ text: String, _ points: Double, _ weight: NSFont.Weight, width: Double = .greatestFiniteMagnitude) -> CGSize {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: points, weight: weight)])
            .boundingRect(with: NSSize(width: max(20, width), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
    }

    /// What is left for the text beside the mode icon and the badge.
    private static func room(_ line: RemoteHelp.Line, _ width: Double) -> Double {
        var room = width
        if line.mode != nil { room -= 25 }
        switch line.variant {
        case .press: break
        case .twice: room -= size(tr("twice"), 14, .medium).width + 21
        case .hold: room -= size(tr("hold"), 14, .medium).width + 21
        }
        return room
    }

    /// Beside a badge a long text would shrink to a narrow column: it goes below the badge instead.
    private static func stacks(_ line: RemoteHelp.Line, _ width: Double, _ font: Double) -> Bool {
        line.variant != .press && size(line.text, font, .regular).width > room(line, width)
    }

    /// From the button across, then to its label, which may sit a little higher or lower.
    private func leader(from start: CGPoint, edge x: Double, to y: Double) -> some View {
        ZStack {
            Path { p in
                p.move(to: start)
                p.addLine(to: CGPoint(x: x + (x < start.x ? 16 : -16), y: start.y))
                p.addLine(to: CGPoint(x: x, y: y))
            }
            .stroke(.white.opacity(0.35), lineWidth: 1.5)
            Circle().fill(.white.opacity(0.8)).frame(width: 7, height: 7).position(start)
        }
    }

    private func label(_ part: RemoteHelp.Part, _ title: String, leading: Bool, _ width: Double, _ font: Double) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 4) {
            Text(title).font(.system(size: 16, weight: .semibold)).opacity(0.6)
            ForEach(help.lines[part] ?? [], id: \.self) { line(in: $0, leading: leading, width, font) }
        }
        .frame(width: width, alignment: leading ? .leading : .trailing)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func line(in line: RemoteHelp.Line, leading: Bool, _ width: Double, _ font: Double) -> some View {
        let marks = HStack(spacing: 7) {
            if let mode = line.mode {
                Image(systemName: mode == .trackpad ? "cursorarrow" : "appletvremote.gen4").font(.system(size: 15)).frame(width: 18)
            }
            switch line.variant {
            case .press: EmptyView()
            case .twice: badge(tr("twice"))
            case .hold: badge(tr("hold"))
            }
        }
        let text = Text(line.text).font(.system(size: font)).multilineTextAlignment(leading ? .leading : .trailing)
        Group {
            if Self.stacks(line, width, font) {
                VStack(alignment: leading ? .leading : .trailing, spacing: 2) { marks; text }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 7) { marks; text }
            }
        }
        .opacity(line.mode == nil || line.mode == help.mode ? 1 : 0.45)
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(.system(size: 14, weight: .medium)).lineLimit(1).fixedSize()
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(.white.opacity(0.16)))
    }
}

/// Draws the picture to a PNG, to check it without the remote:
/// ARemote -renderHelp out.png [-renderProfile Music] [-renderMode remote] [-renderWidth 1240] [-renderTouchpadOff YES] [-renderGestures YES]
/// With -renderMenu YES the on-screen menu stands to the left of it, as on the screen.
@MainActor func renderHelp(to path: String) {
    let d = UserDefaults.standard
    let profile = Profile.builtIn.first { $0.name == d.string(forKey: "renderProfile") } ?? .fallback
    let mode = d.string(forKey: "renderMode").flatMap(Profile.Mode.init) ?? profile.mode
    let help = RemoteHelp(profile: profile, mode: mode, touchpadOn: !d.bool(forKey: "renderTouchpadOff"), zoomEverything: false,
                          airMouse: d.bool(forKey: "renderGestures"), tiltGestures: d.bool(forKey: "renderGestures"))
    let width = d.double(forKey: "renderWidth") > 0 ? d.double(forKey: "renderWidth") : 1240
    let menu = d.bool(forKey: "renderMenu") ? MenuNavigator(title: "ARemote", SystemMenu().root) : nil
    let picture = RemoteHelpView(help: help.fitted(to: width)).frame(width: width, height: 900)
    let view = HStack(spacing: 24) {
        if let menu { MenuView(nav: menu).background(RoundedRectangle(cornerRadius: 22).fill(Color(white: 0.17))) }
        picture
    }
    .padding(menu == nil ? 0 : 24).background(Color(white: 0.11)).environment(\.colorScheme, .dark)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    guard let image = renderer.cgImage,
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
    try? png.write(to: URL(fileURLWithPath: path))
}
