# Settings and About Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Charcoal Settings window with a spelled-out shortcut line and no Test line; an About window in the right-click menu; no automatic icons in that menu; the copyright says dd/l software.

**Architecture:** One shared palette type replaces the launcher's private colours, used by the AppKit launcher and the SwiftUI Settings and About views. `AboutWindow` is a window controller built like `SettingsWindow`, with the Cmd-W window subclass and focus handback shared rather than copied. The shortcut-test routing is removed from `Settings`, `SettingsWindow`, `SettingsWindowModel` and `CompositionRoot`.

**Tech Stack:** Swift 6.2 tools, Swift 6 language mode, macOS 26, AppKit and SwiftUI, Swift Testing. Build: `swift build`; tests: `swift test`; bundle: `./Scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-05-settings-about-polish-design.md` (approved; decisions D14 to D18 in `.superpowers/sdd/2026-11-30-takeoff-launcher/progress.md`).

## Global Constraints

- The user's rules override the skill: write tests AFTER the implementation of each task, never before (no TDD). Never run `git` (there is no repository; the user commits).
- No browser or UI automation and no screenshots; layout and colours are checked by the user by hand.
- Colours, exactly (sRGB, 0 to 255): background 27,32,40 (alpha 0.96 on the launcher panel, opaque in Settings and About); border 73,82,95; raised surface (search pill, Settings boxes) 44,52,63; primary text 243,246,250; muted text 180,189,201. Error lines stay red.
- About lines, exactly: `TakeOff Launcher © 2026 Drew D. Lenhart`, `dd/l software`, `Version 1.0.0` (from `CFBundleShortVersionString`; `Version dev` when there is none).
- Copyright, exactly: `NSHumanReadableCopyright` = `© 2026 Drew D. Lenhart, dd/l software`.
- Spelled-out modifiers, exactly: `Ctrl`, `Option`, `Shift`, `Cmd`, in that order, joined with ` + `; no Windows names (Alt, Win).
- Alerts and error messages keep the symbol form (`⇧⌘Space`).
- Follow the code's existing style: doc comments on every non-private type and member, intention-revealing names, early returns, fail fast.
- After each task: `swift build` with no warnings and all tests passing (403 before this plan; the count changes as tests are removed and added).

## Review Focus

1. A shortcut whose key has no layout character (keycode with no name) spells out as `Key <n>`, like the symbol form: covered in Task 2's tests.
2. Recording a refused shortcut (Shift-only) leaves the spelled-out line showing the shortcut still in use, not the refused one: Task 2 test `theSpelledOutLineFollowsTheShortcutInUse`.
3. Choosing About while the About window is already open brings that window forward; it never opens a second one: Task 3 keeps one lazily made window, checked by hand (window ordering cannot be tested without UI).
4. A press of the global shortcut while Settings is key now opens the launcher; an open alert still comes first (D10): Task 1 test `aShortcutPressWhileAnAlertIsOpenBringsTheAlertForwardInstead` (existing) plus `aShortcutPressAlwaysTogglesTheLauncherWhenNoAlertIsOpen`.
5. Problems in the menu stay at the top, above About: Task 3 test `problemsComeBeforeAbout`.

---

### Task 1: Remove the Settings test line (D15)

**Files:**
- Modify: `Sources/TakeOff/System/Settings.swift` (remove `shortcutTestListener` and its doc comment)
- Modify: `Sources/TakeOff/System/SettingsWindow.swift` (remove `windowDidBecomeKey`, `windowDidResignKey`, and the listener line in `windowWillClose`)
- Modify: `Sources/TakeOff/System/SettingsWindowModel.swift` (remove `testPressCount`, `testText`, `shortcutWasPressed`, and the reset in `refresh`)
- Modify: `Sources/TakeOff/System/SettingsView.swift` (remove the `LabeledContent("Test")` row; update the type's doc comment)
- Modify: `Sources/TakeOff/CompositionRoot.swift:110-119` (`shortcutWasPressed`: alert forward, else `presenter.toggle()`; update its doc comment)
- Test: `Tests/TakeOffTests/CompositionRootTests.swift`, `Tests/TakeOffTests/SettingsTests.swift`

**Interfaces:**
- Produces: `Settings` without `shortcutTestListener`; `SettingsWindowModel` without test members. Tasks 2 and 3 build on these files.

- [ ] **Step 1: Remove the members and routing listed above.** `grep -rn 'shortcutTestListener\|testText\|testPressCount\|shortcutWasPressed' Sources` must then show only `CompositionRoot.shortcutWasPressed` (the global-shortcut handler, which stays).
- [ ] **Step 2: Build.** Run `swift build`. Expected: success, no warnings.
- [ ] **Step 3: Update tests.** Delete `anOpenAlertComesBeforeTheSettingsTest` (CompositionRootTests) and `testPressesAreCountedAndForgottenWhenTheWindowOpensAgain` (SettingsTests). Add to CompositionRootTests:

```swift
@Test func aShortcutPressAlwaysTogglesTheLauncherWhenNoAlertIsOpen() throws {
    let parts = try Parts()
    parts.root.activateShortcut()
    parts.pressShortcut()
    #expect(parts.root.presenter.isOpen)
    parts.pressShortcut()
    #expect(!parts.root.presenter.isOpen)
}
```

  (If an existing test already asserts exactly this, keep that one and skip the new test; say so in the report.)
- [ ] **Step 4: Run tests.** Run `swift test`. Expected: all pass.

---

### Task 2: Shared palette, charcoal Settings, spelled-out shortcut (D14, D16)

**Files:**
- Create: `Sources/TakeOff/Appearance/TakeOffColors.swift`
- Modify: `Sources/TakeOff/Launcher/LauncherContentView.swift:12-16` (use `TakeOffColors` in place of its five private colours; pixels unchanged)
- Modify: `Sources/TakeOff/System/ShortcutText.swift` (add `spelledOutText(for:)`)
- Modify: `Sources/TakeOff/System/SettingsWindowModel.swift` (add `spelledOutShortcutText`)
- Modify: `Sources/TakeOff/System/SettingsView.swift`, `Sources/TakeOff/System/SettingsWindow.swift`
- Test: `Tests/TakeOffTests/ShortcutTests.swift`, `Tests/TakeOffTests/SettingsTests.swift`

**Interfaces:**
- Produces (used by Task 3):
  - `@MainActor enum TakeOffColors` with `static let` members of type `NSColor`: `panelBackground` (27,32,40, alpha 0.96), `windowBackground` (27,32,40, alpha 1), `border` (73,82,95), `raisedSurface` (44,52,63), `primaryText` (243,246,250), `mutedText` (180,189,201). The type's doc comment says this is the one palette for the launcher, Settings and About. SwiftUI uses `Color(nsColor:)`.
  - `ShortcutText.spelledOutText(for shortcut: Shortcut) -> String`, as in `"Shift + Cmd + Space"` (no parentheses; the view adds them).
  - `SettingsWindowModel.spelledOutShortcutText: String`, kept in step with `shortcutText` (set in `refresh` and `record`).

- [ ] **Step 1: Create `TakeOffColors` and switch `LauncherContentView` to it.** The launcher must draw exactly as before.
- [ ] **Step 2: Add `spelledOutText(for:)`.** Modifier words in the order Ctrl, Option, Shift, Cmd, then the key's word, joined with ` + `. Key words: where `specialKeyNames` uses a symbol, use a word: Return, Enter (keypad enter), Tab, Delete, Forward Delete, Esc, Left Arrow, Right Arrow, Up Arrow, Down Arrow, Home, End, Page Up, Page Down. Every other key uses the same name as the symbol form (Space, Help, F1 to F20, the layout character, `Key <n>`). One lookup function returns the key name for either form, so the layout code is not duplicated.
- [ ] **Step 3: Add `spelledOutShortcutText` to the model.**
- [ ] **Step 4: Restyle Settings.** On the window: `appearance = NSAppearance(named: .darkAqua)` and `backgroundColor = TakeOffColors.windowBackground`. In the view: `.scrollContentBackground(.hidden)` with the window background behind the form; section boxes in `raisedSurface` (for example `.listRowBackground`); primary text in `primaryText`; hint lines and the spelled-out line in `mutedText`, `.font(.callout)`; error lines stay `.red`. Under the shortcut button, show `"(\(model.spelledOutShortcutText))"` right-aligned under it while not recording; while recording, hide it (the recording hint already explains what to do). If the grouped form ignores the box colour on macOS 26, stop and report what you tried instead of building a custom layout.
- [ ] **Step 5: Build.** Run `swift build`. Expected: success, no warnings.
- [ ] **Step 6: Write tests.** In `ShortcutTextTests`:

```swift
@Test func theStandardShortcutIsSpelledOut() {
    #expect(ShortcutText.spelledOutText(for: .standard) == "Shift + Cmd + Space")
}
@Test func everyModifierIsSpelledOutInMenuOrder() throws {
    // same everyModifier F5 shortcut as the existing symbol test
    #expect(ShortcutText.spelledOutText(for: everyModifier) == "Ctrl + Option + Shift + Cmd + F5")
}
@Test func symbolKeysAreSpelledAsWords() throws {
    #expect(ShortcutText.spelledOutText(for: try Shortcut(keyCode: UInt32(kVK_Return), modifiers: UInt32(optionKey))) == "Option + Return")
    #expect(ShortcutText.spelledOutText(for: try Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(controlKey))) == "Ctrl + Left Arrow")
}
```

  Plus one test that a keycode with no name gives `"... + Key <n>"`, matching however the existing symbol tests cover that case (if they do not, pick a keycode `UCKeyTranslate` cannot name and assert both forms end in `Key <n>`).
  In `SettingsTests`:

```swift
@Test func theSpelledOutLineFollowsTheShortcutInUse() {
    let fixture = SettingsFixture()
    let model = makeModel(fixture)
    #expect(model.spelledOutShortcutText == "Shift + Cmd + Space")
    model.startRecording()
    model.record(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey))
    #expect(model.spelledOutShortcutText == "Ctrl + Option + K")
    model.startRecording()
    model.record(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(shiftKey))  // refused: Shift only
    #expect(model.spelledOutShortcutText == "Ctrl + Option + K")
}
```

  (Use whatever the existing tests use for a refused recording if Shift-only is refused elsewhere than `Shortcut.init`.)
- [ ] **Step 7: Run tests.** Run `swift test`. Expected: all pass.

---

### Task 3: About window, menu without automatic icons, copyright (D17, D18)

**Files:**
- Create: `Sources/TakeOff/System/ClosableWindow.swift` (moved out of `SettingsWindow`, unchanged behaviour)
- Create: `Sources/TakeOff/System/AboutText.swift`, `Sources/TakeOff/System/AboutView.swift`, `Sources/TakeOff/System/AboutWindow.swift`
- Modify: `Sources/TakeOff/System/SettingsWindow.swift` (use the shared `ClosableWindow`)
- Modify: `Sources/TakeOff/System/MenuBarMenu.swift` (About command; no automatic images)
- Modify: `Sources/TakeOff/System/MenuBarItem.swift` (lazy `AboutWindow`, `openAbout` action)
- Modify: `Resources/Info.plist` (`NSHumanReadableCopyright`)
- Test: `Tests/TakeOffTests/MenuBarTests.swift`, new `Tests/TakeOffTests/AboutTests.swift`

**Interfaces:**
- Consumes: `TakeOffColors` (Task 2); `FocusHandback.handFocusBack(to:)` (existing).
- Produces:
  - `final class ClosableWindow: NSWindow` (internal), the Cmd-W subclass now private inside `SettingsWindow`.
  - `enum AboutText` with `static let creditLine = "TakeOff Launcher © 2026 Drew D. Lenhart"`, `static let companyLine = "dd/l software"`, `static func versionLine(bundleVersion: String?) -> String` (`"Version 1.0.0"`, or `"Version dev"` for nil or empty), and `static var versionLineForRunningApp: String` reading `CFBundleShortVersionString`, like `VersionLabel`.
  - `@MainActor final class AboutWindow: NSObject, NSWindowDelegate` with `func show()`, the same shape as `SettingsWindow.show()`: remembers the previous frontmost app, centres only when not already visible, activates TakeOff, `makeKeyAndOrderFront`; `windowWillClose` hands focus back. Window: title `About TakeOff`, `[.titled, .closable]`, `darkAqua`, `windowBackground`, not released when closed.
  - `MenuBarMenu.Commands` gains `let openAbout: Selector` (first parameter).

- [ ] **Step 1: Move `ClosableWindow` to its own file** and use it from `SettingsWindow`.
- [ ] **Step 2: Add `AboutText`, `AboutView`, `AboutWindow`.** `AboutView`: a centred `VStack` about 300 points wide with comfortable padding: `NSApp.applicationIconImage` at 96 points, `creditLine` in `primaryText` (headline weight), `companyLine` in `primaryText`, `versionLineForRunningApp` in `mutedText` (callout), all on the window background.
- [ ] **Step 3: Add About to the menu.** Order: problems section (if any, unchanged), then `About TakeOff`, separator, `Settings…`, `Rescan Applications`, separator, `Quit TakeOff`. `MenuBarItem` gets `private lazy var aboutWindow = AboutWindow()` and `@objc private func openAbout() { aboutWindow.show() }`.
- [ ] **Step 4: Stop macOS 26's automatic menu icons.** The user wants no icon next to Settings (macOS adds a gear by itself; TakeOff sets no image), and About must not gain one either. The AppKit headers in the SDK show no public opt-out property. Find the supported mechanism (Apple's macOS 26 AppKit release notes or documentation; for example an `Info.plist` key or a documented `UserDefaults` key that turns off automatic menu item images for the app). Use only a documented mechanism; do not use private API, and do not rename "Settings…" to dodge it. If no documented mechanism exists, STOP and report what you found before changing anything, so the controller can ask the user.
- [ ] **Step 5: Set the copyright** in `Resources/Info.plist` to `© 2026 Drew D. Lenhart, dd/l software`.
- [ ] **Step 6: Build.** Run `swift build`, then `./Scripts/build-app.sh`. Expected: both succeed, no warnings; `plutil -extract NSHumanReadableCopyright raw build/TakeOff.app/Contents/Info.plist` prints the new line.
- [ ] **Step 7: Write tests.** In `MenuBarTests`, give `Target` an `@objc func about() {}`, pass it, and change the expected titles:

```swift
@Test func withoutProblemsTheMenuHoldsOnlyTheCommands() {
    let titles = makeMenu([]).items.map(\.title)
    #expect(titles == ["About TakeOff", "", "Settings…", "Rescan Applications", "", "Quit TakeOff"])
}
@Test func problemsComeBeforeAbout() {
    let menu = makeMenu(["First problem."])
    #expect(menu.items[0].isSectionHeader)
    #expect(menu.items.firstIndex { $0.title == "About TakeOff" }! > 1)
}
```

  If Step 4's mechanism is a per-item or per-menu property, add a test asserting it on every command item. New `AboutTests`:

```swift
@Test func theCreditLinesAreExact() {
    #expect(AboutText.creditLine == "TakeOff Launcher © 2026 Drew D. Lenhart")
    #expect(AboutText.companyLine == "dd/l software")
}
@Test(arguments: [("1.0.0", "Version 1.0.0"), ("", "Version dev")])
func theVersionLineNamesTheBundleVersion(bundleVersion: String, expected: String) {
    #expect(AboutText.versionLine(bundleVersion: bundleVersion) == expected)
}
@Test func noBundleVersionIsDev() {
    #expect(AboutText.versionLine(bundleVersion: nil) == "Version dev")
}
```

- [ ] **Step 8: Run tests.** Run `swift test`. Expected: all pass.

---

## Hand checks for the user (after Task 3, on build/TakeOff.app)

1. Settings: charcoal background, lighter boxes, white text, grey hints, no Test row.
2. `(Shift + Cmd + Space)` under the shortcut button; record Ctrl+Option+K and it changes to `(Ctrl + Option + K)`; the line hides while recording; restore Shift+Cmd+Space.
3. With Settings in front, the shortcut opens the launcher.
4. Right-click the menu bar icon: About TakeOff first, no icons beside any item.
5. About: icon, the two credit lines, version 1.0.0; choosing About again doesn't open a second window; Cmd-W closes it and focus returns to the previous app.
6. Finder > Get Info on build/TakeOff.app shows `© 2026 Drew D. Lenhart, dd/l software`.
7. The launcher looks exactly as before.
