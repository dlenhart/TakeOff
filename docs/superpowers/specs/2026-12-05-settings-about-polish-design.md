# Settings and About polish (design, short)

Date: 2026-12-05. Decisions D14 to D18 in the ledger. Size: a small change. **Approved by the user 2026-12-05.**

## Intent

The user runs TakeOff every day. The light Settings window doesn't match the dark launcher. The "Test" line
reads like leftover test text. The ⇧⌘ symbols mean nothing to people using a Windows keyboard on a Mac. And
there's no About window naming the author and version.

## Goals

1. **Charcoal Settings (D14).** The Settings window uses the launcher's colours: background RGB 27,32,40;
   grouped boxes in the search pill's colour 44,52,63; primary text 243,246,250; muted text 180,189,201.
   Error lines stay red. Controls draw in dark mode (`darkAqua` on the window, as LauncherWindow does).
2. **No Test line (D15).** Remove the Settings "Test" row, `SettingsWindowModel.testText`, `testPressCount`,
   `shortcutWasPressed`, `Settings.shortcutTestListener`, the key/resign-key routing in `SettingsWindow`, and the
   branch in `CompositionRoot` (line ~114), along with their tests. Pressing the shortcut while Settings is in
   front opens the launcher like anywhere else.
3. **Spelled-out shortcut (D16).** Under the shortcut button, a muted line such as `(Shift + Cmd + Space)`.
   It updates as soon as a new shortcut is recorded, and is hidden while recording, when the "Type the new
   shortcut…" hint takes its place.
4. **About window (D17).** "About TakeOff" is the first command of the right-click menu, followed by a separator.
   When problems are listed they stay at the top, above it (builder's call: problems need attention first).
   It opens a small charcoal window, title "About TakeOff", with these lines centred:
   - the app icon (from the bundle's icon, `NSApp.applicationIconImage`)
   - `TakeOff Launcher © 2026 Drew D. Lenhart`
   - `dd/l software`
   - `Version 1.0.0` in muted text, from `CFBundleShortVersionString`; `Version dev` under `swift run`
     (the same source as VersionLabel)
   It closes with the red button or Cmd-W, gives focus back to the previous app like Settings does, and
   choosing About again while it's open brings it forward rather than opening a second one.
5. **No menu icons (D19, added by the user mid-planning).** macOS 26 puts a gear beside "Settings…" on its
   own; the user finds it odd. No item in the right-click menu shows an icon, About included. Use only a
   documented way to turn this off; if none exists, ask the user before anything else.
   **Outcome (D20):** none exists on macOS 26; the user chose to leave the gear. Revisit on macOS 27.
6. **Company name (D18).** `NSHumanReadableCopyright` becomes `© 2026 Drew D. Lenhart, dd/l software`.

## Non-goals

- No change to the launcher panel, or to how recording works or is validated.
- Alerts and error messages keep the symbol form (⇧⌘Space).
- No Restore Default button (not requested).

## Approaches considered

- **Settings colours:** exact launcher colours (picked) vs plain system dark mode (less code, but its grey
  doesn't match the launcher).
- **About:** a custom SwiftUI window (picked: matches the launcher, exact lines) vs macOS's built-in About
  panel (`orderFrontStandardAboutPanel`: light, fixed layout).
- **Test line:** remove (picked; the launcher opening is the test, and the Task 8 review flagged the routing
  as awkward) vs relabel.

## Builder's calls (marked as such)

- The shared colours move out of `LauncherContentView` into one `TakeOffColors` type (the palette), used by the
  launcher, Settings and About, so they can't drift. Settings and About get them as SwiftUI `Color`s.
- Spelled-out text follows the symbol order macOS uses (Ctrl, Option, Shift, Cmd), so it lines up with the
  button: `(Shift + Cmd + Space)`. Modifiers are named Ctrl, Option, Shift, Cmd; no Windows names such as
  Alt or Win (user's choice). It comes from a new function next to `ShortcutText.text(for:)`, sharing its
  key names, with words for keys shown as symbols (↩ → Return, ⇥ → Tab, ← → Left Arrow, and so on).
- The About window is its own controller, `AboutWindow`, built like `SettingsWindow` (the closable window
  subclass and focus handback are shared rather than copied).
- Window sizes: Settings keeps its 460-point width; About is about 300 points wide.

## Tests (after implementation)

Unit tests: spelled-out text for every modifier combination and the special keys; the menu's item order
starting with About; the About text lines, version and dev; the removal leaves no test routing (CompositionRoot
always opens the launcher). The colours, layout and focus handback are checked by hand.

## Hand checks for the user

Settings looks charcoal with white text; the spelled-out line changes after recording; the shortcut opens the
launcher while Settings is in front; About appears from the right-click menu with the four lines; Cmd-W closes
it and focus returns; Finder's Get Info shows the new copyright.
