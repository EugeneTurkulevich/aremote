# ARemote

**English** · [Українська](README.uk.md)

Control a Mac with the first-generation Apple TV Siri Remote (A1962): cursor, media, an on-screen menu and a keyboard. The app lives in the menu bar. The interface is in English and Ukrainian and follows the system language.

Tested only on macOS 27.3 with Apple silicon and an A1962 remote (Bluetooth `004C:026D`). Other remotes are not recognized.

## Controls

The remote has two modes: **trackpad** (cursor) and **remote** (swipes act as arrow keys). The active app selects the mode, and Siri switches it by hand. A profile may want another mode while the app's full-screen window is in front: video players (IINA, mpv, QuickTime, Apple TV, YouTube, Netflix) and Google Photos are in trackpad mode in a window, to pick a file, an episode or a photo, and switch to remote mode on the full screen and back when it ends, however that happens. A mode chosen with Siri is kept for the app until ARemote quits, separately in a window and on the full screen.

| Button | Short press | Long press (0.5 s) |
|---|---|---|
| Touchpad, one finger | cursor or arrow keys | |
| Touchpad, two fingers | scroll (trackpad mode) | |
| Touchpad click | click, drag, or the profile's action; with two fingers: right click (trackpad mode) | |
| Menu | the profile's action, usually Escape | list of open apps (Cmd-Tab) |
| TV | on-screen menu; pressed twice: previous app | Mission Control |
| Siri | trackpad / remote mode; pressed twice: zoom everything on or off | turn the touchpad off or on |
| Play/Pause | play or pause the active player; in trackpad mode Spotify or Music if one is playing or paused, otherwise Return, unless the profile has its own action | full screen |
| Volume | volume; switches Spaces in Mission Control, moves through the menu and the app list | repeat |

**On-screen menu:** swipe or use the volume buttons to move, Play or click to select, Menu to go back, TV or Esc on the Mac's keyboard to close. On “Sound” and “Brightness”, swipe left or right to change the value. The menu has media, open apps, the keyboard, sound output, display brightness, files, sleep and closing a window. When the screen is wide enough, the menu moves to the left and a picture of the remote takes the rest of the width: beside each button it says what the button does in both modes, for a press, a double press and a long press, with the active app's profile.

![On-screen menu with the picture of the remote beside it](docs/menu.en.png)

**List of open apps:** swipe left or right or use the volume buttons to move, Play or click to switch, Menu or TV to cancel. It closes by itself after 10 seconds.

In the menu and in the app list, swipes in the middle of the touchpad move at once. Swipes up and down at the left quarter change the brightness, at the right quarter the system volume; like in remote mode, they count after the finger rests for a moment.

**On-screen keyboard:** Play or click types, Siri changes the language (Ukrainian / English), Menu, TV or Esc on the Mac's keyboard closes it. It opens at the bottom and moves to the top, or back, when it would cover the text field; hold Siri to move it yourself, for apps that do not say where the field is.

In remote mode a swipe counts only when the finger rests for a moment (0.2 s, within about 4 mm) before it moves: a finger that brushes past does nothing. The zones below go by where the finger rested. The touchpad also has zones, so a thumb resting on it to press changes nothing. Swipes left and right (seeking in a player) count only when they start at the top quarter. Swipes up and down at the right quarter do what the profile says (usually the volume), at the left quarter they change the brightness of the display with the cursor (most external displays cannot be changed); in the middle they do nothing. In the Video and Music profiles a click at the left quarter goes to the start or the previous track, at the right quarter to the next one. Google Photos is different: a swipe left or right turns one photo, wherever it starts and without a rest, and so does a click or a light tap at the left or right quarter.

The touchpad works in the menu, in the app list and on the keyboard even when it is turned off. Whether it is on is kept after a restart.

## Cinema mode

Off by default; turn it on with “Cinema mode for full-screen video” in the app's menu. While a full-screen video from Apple TV, IINA, mpv, Netflix or YouTube (the last two as web apps) is in front, the keyboard backlight goes off and the menu bar is hidden. Both come back when you leave the video. It works without the remote, as long as ARemote is running.

## Zoom for dialogs and menus

Within a minute of using the remote, the screen zooms in by itself on file dialogs, on the menu bar and on menus, in any app. It follows the cursor and zooms out when the dialog or menu closes. At the desk, without the remote, nothing changes. As soon as the Mac's own keyboard, trackpad or a mouse is used, the zoom and the cursor spotlight go off at once, until the remote is used again. “Zoom dialogs and menus” in the app's menu sets the level, from 1.25× to 2.5× (1.5× at first), or turns it off.

To enlarge the whole screen, press Siri twice or check “Zoom everything in trackpad mode” in the app's menu. It works in trackpad mode while the remote is in use; in remote mode, and 15 seconds after the remote was last used, only dialogs and menus are enlarged. The choice is kept after a restart.

## Installation

You need the Command Line Tools (Xcode is not required) and an Apple Development certificate in the Keychain. Set `SIGN_IDENTITY` to use another certificate. The signature has to stay the same, or macOS forgets the permissions after every build.

```sh
scripts/install.sh --restart   # build, install to ~/Applications and restart
scripts/install.sh             # only build and install
scripts/test.sh                # automated tests
```

`INSTALL_DIR` sets another folder, for example `INSTALL_DIR=/Applications scripts/install.sh`.

1. Pair the remote in Bluetooth settings. If it does not show up, hold Menu and Volume Up close to the Mac.
2. Quit other remote apps (SiriMote, Remote Buddy): only one can read the remote.
3. Open ARemote and grant the permissions.
4. If you like, turn on “Open at login” in the app's menu.

### Permissions

| Permission | What it is for |
|---|---|
| Privacy & Security → System & App Protection Override, full | cursor, keys, window control |
| Automation → Spotify, Music | Play and tracks in exactly these players; macOS asks by itself |
| Folders (Documents, Downloads and so on) | the “Files” section; macOS asks by itself |
| Bluetooth | “Reconnect the remote” in the app's menu; macOS asks at the first use |

The first permission is broad: an app that has it can control every other app. While it is missing, ARemote's menu shows “Allow control of the Mac…”.

## App profiles

There are built-in profiles for IINA, mpv, QuickTime, Apple TV, Music, Spotify, Keynote, YouTube, YouTube Music, Netflix and Google Photos. Add your own with “Edit profiles…”. The file is here:

`~/Library/Application Support/ARemote/profiles.json`

It takes priority over the built-in profiles, which still cover the apps it does not mention. Changes are picked up when you open ARemote's menu, and an error in the file is shown there too.

```json
[
  {
    "name": "Video",
    "apps": ["com.colliderli.iina", "site:netflix.com"],
    "mode": "trackpad",
    "fullScreenMode": "remote",
    "actions": {
      "select": "key:space",
      "playPause": "key:space",
      "fullScreen": "key:f"
    }
  }
]
```

- **`version`**: only in copies of built-in profiles. When ARemote brings a newer built-in profile, the copy is updated, but everything you have changed stays yours. The file as it was before goes to `profiles.previous.json`. Remove `version` from a changed profile and it will never be updated.
- **`apps`**: a bundle ID, or `site:address` for Safari and Chrome web apps.
- **`mode`**: `trackpad` or `remote`.
- **`fullScreenMode`**: the mode while the app's full-screen window is in front; without it, the same as `mode`.
- **`freeSwipes`**: `true` lets swipes left and right count anywhere on the touchpad and at once in remote mode, one step for each touch, and makes a light tap at the left or right quarter do the same as a click there; for turning photos or pages.
- **`pointer`**: `true` shows the red dot in remote mode while the air mouse is on.
- **`actions`**: `up`, `down`, `left`, `right`, `select`, `menu`, `playPause`, `fullScreen`, and `selectLeft` and `selectRight` for a click at the left or right quarter of the touchpad. Anything missing comes from the default profile; a click at the edges that no profile names does what `select` does. In trackpad mode `playPause` is `music` unless the app's own profile names it.
- **`trackpadActions`**, **`remoteActions`**: the same inputs, only in that mode, before `actions`. On YouTube, Netflix and Google Photos, Menu goes back (`key:cmd+[`) in a window, in trackpad mode. On the full screen it stays Escape for the video sites, which leaves it, and in Google Photos it goes back and leaves it (`leavefullscreen`); in Apple TV it closes the window a film plays in (`closeplayer`), but not the library.

| Action | Meaning |
|---|---|
| `key:cmd+shift+left` | a key with the modifiers `cmd`, `shift`, `alt`, `ctrl` |
| `media:next` | a media key (`volumeUp`, `volumeDown`, `playPause`, `next`, `previous`); macOS picks the player |
| `player:playPause` | a command to the active player, Music or Spotify (`playPause`, `next`, `previous`) |
| `fullscreen` | enter or leave full screen in the active window |
| `leavefullscreen` | Escape, then leave full screen if the window is still in it |
| `music` | play or pause Spotify or Music, whichever is playing or was paused; Return when there is nothing to play |
| `none` | nothing |
| `click` | a left click where the cursor is |
| `closeplayer` | close the window in front if it has no title, as a player's window; Escape otherwise |

For all key names, see `codes` in `Sources/Profiles/Action.swift`.

## Limitations

- **Private APIs.** The touchpad is read through MultitouchSupport. Display brightness, the keyboard backlight, the zoom, switching to full-screen windows, detecting Mission Control and reconnecting the remote rely on macOS internals. A system update may break them.
- **Waking up.** Any button turns a dark display back on, but the remote cannot wake a Mac that is really asleep. For that reason “Turn the display off” in the on-screen menu keeps the Mac itself awake while it is on power. If macOS asks for a password after that, you need the keyboard or Touch ID.
- **Touches nobody made.** The remote's touchpad now and then gets stuck and reports fingers that are not there: the cursor then scrolls instead of moving, and a click becomes a right click. The app leaves such touches out, but not always; “Reconnect the remote” in the app's menu clears the fault; the remote comes back in a few seconds or at the next button press.
- **YouTube and Netflix** are controlled with the sites' own keys: if the cursor is in the search field, Play types a character there.
- **The remote's microphone and IR transmitter** are not supported.

## Air mouse (prototype)

Off at first; “Air mouse” in the on-screen menu or in the app's menu turns it on. In trackpad mode, rest a finger on the touchpad for a moment (0.2 s) and turn the remote: the cursor follows. Lift the finger to stop and to take the remote more comfortably. A finger that slides moves the cursor as usual. The motion sensors run only while the touchpad is in use and are turned off after 30 seconds, to save the remote's battery.

In a presentation (the Keynote profile, remote mode) with the air mouse on, a resting finger shows a red dot that follows the turning remote.

## Tilt gestures (prototype)

Off at first; turned on by “Tilt gestures” in either menu.

- **Volume:** hold a volume button and roll the remote like a knob. Either button turns both ways: clockwise is louder. While you turn, the button itself changes nothing; a short press is still one step (on release), and holding it without turning starts the repeat after 0.8 s.
- **Brightness:** hold a volume button and tilt the nose up (brighter) or down (darker). Whichever movement comes first, rolling or tilting, counts until the button is released. It is the brightness of the display with the cursor; most external ones cannot be changed.
- **Seeking** (remote mode): rest a finger in the top quarter of the touchpad and roll the remote to a side; the further, the faster. It repeats the profile's left and right keys, so it is off where these change tracks or turn photos and slides.
- **Seeking with circles** (remote mode): rest a finger below the top quarter and draw circles in the air with the remote: clockwise goes forward, counterclockwise back, a quarter of a turn for each step. It begins after about three quarters of a circle, so that a wave of the hand does nothing.
- **Scrolling** (trackpad mode): rest two fingers and tilt the remote: nose down scrolls down, a roll to the right scrolls right, further is faster. One direction at a time: level the remote to change it.

## Diagnostics

```sh
/usr/bin/log show --last 10m --style compact --predicate 'subsystem == "local.aremote"'
scripts/build.sh Probe && open dist/ARemoteProbe.app
```

The probe shows raw button and touchpad events and the state of the permissions. Quit ARemote before you open it.

It also lists every HID interface of the remote and listens to its motion sensors. They are silent until you tick “Motion sensors on”; the probe turns them off again when you untick it or quit, because they use up the battery. Raw sensor reports go to `~/Library/Logs/ARemote/motion.log`.

## Structure

| Module | What it does |
|---|---|
| `RemoteInput`, `CMultitouch` | reading the buttons and the touchpad |
| `PointerEngine` | cursor movement, scrolling, swipes |
| `Profiles` | profiles, actions, web app detection |
| `MenuModel` | menu and keyboard logic |
| `ARemote` | the app: windows, sending events, system actions |
| `Probe` | the diagnostic app |

Translations are in `Resources/<language>.lproj`. The English text in the code is the key; a test checks that nothing is missing.

## License

[MIT](LICENSE)
