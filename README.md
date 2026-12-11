<h1 align="center">TakeOff</h1>

<p align="center">
  <img src="icon.png" alt="TakeOff icon" width="128">
</p>

A small, fast app launcher for the Mac menu bar. Press a shortcut and a carousel of your apps appears in the middle
of the screen, over any window, full-screen apps included. Start typing to find an app, press Return to open it.
Your most-used apps (or the ones you choose) sit in the middle.

There is no download: you build it yourself from this source, which takes a few minutes (below).

<p align="center">
  <img src="Resources/AppScreenShot-1.png" alt="The TakeOff launcher: a row of app icons with Calendar in the middle and a filter field below">
</p>

## Requirements

- macOS 26 or later
- Swift 6.2 toolchain (Xcode 26 or the matching command line tools) to build

## Build it yourself

1. **Install the tools.** Either install Xcode 26 or later from the App Store, or install only the command line
   tools by running this in Terminal:

       xcode-select --install

   Check the version; it must say Swift 6.2 or later:

       swift --version

2. **Open the project folder in Terminal:**

       cd path/to/takeoff-launcher

3. **Build the app:**

       ./Scripts/build-app.sh

   This makes a release build, adds the app icon and the version from the `VERSION` file, signs the app for this
   Mac, and puts it at `build/TakeOff.app`. It ends with `Built …/build/TakeOff.app (version …)`.
   If Terminal says "permission denied", run `chmod +x Scripts/build-app.sh` once, or use
   `bash Scripts/build-app.sh` instead.

4. **Install it.** Quit TakeOff first if it is already running (right-click its menu bar icon, then Quit). Then copy
   the app to Applications and open it:

       cp -R build/TakeOff.app /Applications/
       open /Applications/TakeOff.app

   You can also run it straight from `build/TakeOff.app`.

5. **Look in the menu bar.** TakeOff has no Dock icon and no window at startup: its icon appears in the menu bar,
   and **⇧⌘Space** opens the launcher. Only one copy runs at a time; a second copy says "TakeOff is already
   running" and quits.

6. **Optional: start it at login.** Right-click the menu bar icon, choose Settings…, and turn on Launch at login.

**On another Mac:** the build is signed only for local use (ad hoc), so if you copy `TakeOff.app` to a different
Mac, macOS blocks the first open. Try to open it once, then go to System Settings → Privacy & Security and click
Open Anyway. An app you build on the same Mac opens normally.

## Update or uninstall

- **Update:** quit TakeOff, build again (step 3), and copy the new app over the old one (step 4). Your settings and
  launch history are kept.
- **Uninstall:** quit TakeOff, turn off Launch at login first if you turned it on, then delete
  `/Applications/TakeOff.app`. To remove your data too, delete the folder `~/Library/Application Support/TakeOff`
  and run `defaults delete local.takeoff.launcher` to remove your shortcut and top-app picks.

## How to use

- **Open:** press **⇧⌘Space** (Shift + Cmd + Space), or click the TakeOff icon in the menu bar. The launcher opens
  on the display that holds the pointer.
- **Find an app:** start typing. Names that start with what you type come first, then names with a word that starts
  with it. Upper and lower case and accents don't matter.
- **Move:** Tab or → for the next app, Shift+Tab or ← for the previous one. You can also scroll or swipe sideways
  over the launcher.
- **Open apps:** press Return, or click an app's icon. An app that is already running comes forward.
- **Close:** Esc clears your typing; Esc again closes TakeOff. The shortcut again, a click on the menu bar icon, or a
  click anywhere else closes it too. Focus goes back to the window you were in.
- **In the middle:** your most-used apps, recent use counting more (most-used in the centre, second to the right,
  third to the left, and so on), or your own top apps if you turn that on in Settings.

The ⚙ gear in the launcher's lower left opens Settings, and the ⓘ button beside it opens the help window. Both open
above the launcher, which stays open behind them; close them to go straight back to typing.

## Menu bar menu

Right-click (or Control-click) the TakeOff icon in the menu bar:

- **Problems** (only when there are any): what went wrong, for example an unreadable folder or a history file that
  could not be saved. The menu bar icon shows a warning sign while there are problems.
- **How to Use TakeOff**, **About TakeOff**. The How to Use window has an **About TakeOff** button next to OK that
  swaps it for the About window (opened from the launcher's ⓘ, the launcher stays open behind both).
- **Settings…**, **Rescan Applications**
- **Quit**

## Settings

- **Shortcut:** click the shortcut and press the new one: hold Cmd, Control or Option and press a key (Shift alone
  is not enough; Esc cancels). If macOS refuses it, the old shortcut keeps working. macOS cannot always tell when
  another app uses the same shortcut, so try the new one after recording it.
- **Launch at login:** off by default.
- **Top apps:** turn on "User sets top used apps (max 10)", then **Select apps…** to tick up to ten apps. They come
  first in the order you ticked them (to reorder, untick and tick again); the rest follow by use. Changes show in an
  open launcher right away.

## Which apps are listed

Apps in `/Applications`, `/System/Applications` and `~/Applications` (including subfolders, and following links
such as Safari's), plus Finder. Left out on purpose: uninstallers (any app with "uninstall" in its name) and
background helpers (apps whose Info.plist sets `LSBackgroundOnly`, which have no window to show). Apps inside other
apps are never listed. New or removed apps are picked up on their own; if one is missed, choose
**Rescan Applications**.

## Your data and privacy

- TakeOff needs no special permissions and asks for none. It sends nothing anywhere.
- What you open is remembered only on this Mac, in `~/Library/Application Support/TakeOff/launch-history.json`
  (daily launch counts per app). Only launches made through TakeOff count.
- The shortcut and top-app picks are stored in TakeOff's user defaults; launch at login is kept by macOS.

## Troubleshooting

- **The shortcut does nothing:** another app may own it. Record a different one in Settings, or open TakeOff from
  the menu bar icon.
- **A warning sign on the menu bar icon:** right-click it; the Problems section says what is wrong.
- **An app is missing:** choose Rescan Applications. Only the folders listed above are searched.
- **"TakeOff could not read its launch history":** TakeOff renamed the damaged file to
  `launch-history.unreadable-<date>.json` in the same folder (it never overwrites it) and starts counting afresh.
  Keep or delete the renamed file.
- **History from a newer version:** an older TakeOff will not overwrite it; it stops saving until you run the newer
  version again.

## Development

    swift build      # debug build
    swift test       # unit and integration tests
    swift run TakeOff

- **Architecture:** Ports and Adapters in two modules. `TakeOffCore` (Foundation only) holds matching, ranking, slot
  order, carousel motion and launching logic behind four ports; `TakeOff` holds the AppKit app, the adapters for
  folders, icons, history and `NSWorkspace`, and a Composition Root that wires them. Details:
  `docs/architecture/overview.md` and the ADRs in `docs/architecture/decisions/`.
- **Tests:** core logic is unit-tested with fakes; the history file and folder scan have integration tests with
  temporary folders. Windows, focus, the shortcut and launching are checked by hand.
- **Icons:** `icon.png` is the source of the app icon (made by the build script) and of the menu bar icon (run
  `swift Scripts/make-menu-bar-icon.swift` after changing it).
- **Focus spike:** `Spikes/FocusSpike.swift` is the experiment that proved the panel's focus handling before the app
  was built. Run it with
  `swiftc Spikes/FocusSpike.swift -o "$TMPDIR/focus-spike" && "$TMPDIR/focus-spike"` (quit with Ctrl+C).

## Contributing

Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).

---

© 2026 Drew D. Lenhart, **dd/l software**.
