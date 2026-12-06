# Launcher Stays Behind Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Opening Settings from the launcher's gear keeps the launcher open behind it; closing Settings returns to launching.

**Architecture:** A Mediator, `LauncherSettingsCoordinator`, owned by `CompositionRoot`, talks to the launcher and the Settings window through two small protocols, so the rules are unit-tested without windows. Task 1 gives the panel, presenter and Settings window the capabilities; Task 2 adds the coordinator and wires it.

**Tech Stack:** Swift 6, AppKit, Swift Testing, SwiftPM. `swift build`, `swift test`, `./Scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-06-launcher-stays-behind-settings-design.md`

## Global Constraints

- No git: never run `git commit`; the user commits. Snapshot-and-diff review.
- Settings opened from the menu bar behaves exactly as today.
- Exactly one `SettingsWindow` instance, created only in `CompositionRoot`.
- The launcher keeps `level = .statusBar`; floating Settings sits one level above it.
- End state after closing Settings opened from the gear: previous app frontmost, launcher key, cursor in the search field.
- Fail fast: a launcher that cannot take typing again reports `.internalFault` with an alert, as `LauncherPanel.show` does.
- No UI automation or screenshots; looks and focus are hand checks.

## Review Focus

1. **Activation race on close** — handing focus back activates the previous app asynchronously; making the launcher key before that finishes may lose key status and dismiss it. Expect: launcher key after the activation. Pinned by Task 2 test `closingSettingsHandsFocusBackThenRefocusesTheLauncher` (order) and hand check 3.
2. **Shortcut while recording** — expect no toggle. Pinned by Task 2 test `shortcutIsIgnoredWhileSettingsRecords`.
3. **Launcher dismissed (shortcut/launch) while Settings is open, then Settings closed** — expect normal hand-back, no attempt to refocus a closed launcher. Pinned by Task 2 test `closingSettingsAfterTheLauncherClosedOnlyHandsFocusBack`.
4. **Gear clicked twice / Settings already open from the menu** — expect the same window, now floating, launcher held. Pinned by Task 2 test `gearWithSettingsAlreadyOpenHoldsTheLauncherAndFloatsSettings`.
5. **Outside click while held** — expect both closed. Pinned by Task 2 test `outsideClickWhileHeldClosesSettingsToo`.

---

### Task 1: Capabilities in the panel, presenter and Settings window

**Files:**
- Modify: `Sources/TakeOff/Launcher/LauncherPanel.swift`
- Modify: `Sources/TakeOff/Launcher/LauncherPresenter.swift`
- Modify: `Sources/TakeOff/System/FocusReturningWindowController.swift`
- Modify: `Sources/TakeOff/System/SettingsWindow.swift`
- Test: `Tests/TakeOffTests/LauncherPresenterTests.swift`

**Interfaces (Produces):**
- `LauncherPanel.isHeldOpen: Bool` (default false). While true, `windowDidResignKey` does not dismiss.
- `LauncherPanel.takeTypingAgain()` — `makeKeyAndOrderFront` and make the search field first responder; on failure report `.internalFault` with the same message and alert as `show`.
- `LauncherPresenter.onOutsideClickDismissal: (() -> Void)?` — called after `dismiss()` when the dismissal came from the outside-click monitor (the monitor's handler becomes "dismiss, then call this").
- `FocusReturningWindowController`:
  - `var isFloatingAboveLauncher: Bool` — setting true raises the window to `NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)` and adds `.fullScreenAuxiliary` and `.moveToActiveSpace` to its collection behavior; false restores `.normal` and the original collection behavior.
  - `var handsFocusBackOnClose: Bool` (default true). When false, `windowWillClose` skips `FocusHandback` but still clears `previousApplication` after passing it to `onClose`.
  - `var onClose: ((_ previousApplication: NSRunningApplication?) -> Void)?` — called from `windowWillClose` after `prepareToClose()`.
  - `func close()` — closes the window if visible (used for the outside-click rule).
  - `var isVisible: Bool`.
- `SettingsWindow.isRecording: Bool` — forwards `model.isRecording`.

- [ ] **Step 1: Implement** the members above. `isFloatingAboveLauncher` must apply to the window even if it is set before the window is first made (apply in `makeWindow` too).
- [ ] **Step 2: Write tests** in `LauncherPresenterTests` (use its existing fakes for `OutsideClickMonitor`):
  - `outsideClickDismissesThenReportsIt`: open, fire the fake monitor's click; `#expect(!presenter.isOpen)` and the callback ran once, after `onHide`.
  - `escapeDismissalDoesNotReportAnOutsideClick`: open, `cancel()`; callback not called.
- [ ] **Step 3: Run** `swift test` (all pass, 423 + new) and `swift build` (no warnings).
- [ ] **Step 4: Leave uncommitted.**

---

### Task 2: LauncherSettingsCoordinator and wiring

**Files:**
- Create: `Sources/TakeOff/System/LauncherSettingsCoordinator.swift`
- Modify: `Sources/TakeOff/CompositionRoot.swift` (replace `openSettingsFromPanel`/`showSettingsWindow` with the coordinator; shortcut guard)
- Test: `Tests/TakeOffTests/LauncherSettingsCoordinatorTests.swift`; update `Tests/TakeOffTests/CompositionRootTests.swift` (the old ordering test goes; keep coverage via the coordinator tests)

**Interfaces:**
- Consumes: Task 1 members.
- Produces:
  ```swift
  @MainActor protocol HoldableLauncher: AnyObject {
      var isOpen: Bool { get }              // presenter.isOpen
      var isHeldOpen: Bool { get set }      // LauncherPanel.isHeldOpen
      func takeTypingAgain()
  }
  @MainActor protocol LauncherSettingsWindow: AnyObject {
      var isVisible: Bool { get }
      var isRecording: Bool { get }
      var isFloatingAboveLauncher: Bool { get set }
      var handsFocusBackOnClose: Bool { get set }
      var onClose: ((NSRunningApplication?) -> Void)? { get set }
      func show()
      func close()
  }
  @MainActor final class LauncherSettingsCoordinator {
      init(launcher: HoldableLauncher, settingsWindow: LauncherSettingsWindow,
           handFocusBack: @escaping (NSRunningApplication?, _ then: @escaping () -> Void) -> Void)
      func openSettingsFromLauncher()   // gear
      func launcherDidClose()           // presenter.onHide path, any reason
      func launcherClosedByOutsideClick()
      var shouldIgnoreShortcut: Bool { get }   // settingsWindow.isVisible && isRecording
  }
  ```
  A small adapter (in the coordinator file or `CompositionRoot`) makes `LauncherPanel` + `LauncherPresenter` a `HoldableLauncher`; `SettingsWindow` conforms to `LauncherSettingsWindow` by extension.
- Rules:
  - `openSettingsFromLauncher`: `launcher.isHeldOpen = true`, `isFloatingAboveLauncher = true`, `handsFocusBackOnClose = false`, `show()`.
  - `onClose` (installed once in `init`): if the launcher is still held and open → `isHeldOpen = false`, then `handFocusBack(previous) { launcher.takeTypingAgain() }`; otherwise → `handFocusBack(previous) {}`. Always reset `isFloatingAboveLauncher = false`, `handsFocusBackOnClose = true`.
  - `launcherDidClose`: `isHeldOpen = false`; if Settings is visible, `isFloatingAboveLauncher = false` and `handsFocusBackOnClose = true` (it is now an ordinary window).
  - `launcherClosedByOutsideClick`: if Settings was floating, `close()` it.
  - Real `handFocusBack`: `FocusHandback.handFocusBack(to:)`, then run `then` when `NSWorkspace.didActivateApplicationNotification` names that app (observer removed after one use); if there is no app to hand back to (nil or TakeOff), run `then` at once.
- `CompositionRoot`: creates the coordinator after the panel; `connectPanel()` sets `panel.onOpenSettings` to the coordinator, chains `presenter.onHide` to also call `launcherDidClose()`, sets `presenter.onOutsideClickDismissal` to `launcherClosedByOutsideClick()`. `shortcutWasPressed()` returns early when `coordinator.shouldIgnoreShortcut` (after the alert check). `MenuBarItem` still calls `settingsWindow.show()` directly.

- [ ] **Step 1: Implement** the coordinator, adapter, conformance and wiring. `grep -rn "SettingsWindow(" Sources` must show only `CompositionRoot`.
- [ ] **Step 2: Write tests** with fakes for both protocols and a recording `handFocusBack`:
  - `gearHoldsTheLauncherAndFloatsSettings`: after `openSettingsFromLauncher()`: held, floating, no hand-back on close, `show` called once.
  - `gearWithSettingsAlreadyOpenHoldsTheLauncherAndFloatsSettings`: fake already visible; same expectations.
  - `closingSettingsHandsFocusBackThenRefocusesTheLauncher`: open from gear, fire `onClose(app)`; events in order `handFocusBack(app)`, then `takeTypingAgain` (only once the recorded `then` is run); held false; floating false; hands-back true.
  - `closingSettingsAfterTheLauncherClosedOnlyHandsFocusBack`: gear, `launcherDidClose()` (fake isOpen false), `onClose(app)`; `handFocusBack(app)` and no `takeTypingAgain`.
  - `launcherClosingTurnsSettingsIntoAnOrdinaryWindow`: gear, `launcherDidClose()`: not floating, hands-back true, held false, Settings not closed.
  - `outsideClickWhileHeldClosesSettingsToo`: gear, `launcherClosedByOutsideClick()`: `close()` called.
  - `outsideClickWithMenuOpenedSettingsLeavesItOpen`: Settings visible but not floating, `launcherClosedByOutsideClick()`: `close()` not called.
  - `shortcutIsIgnoredWhileSettingsRecords`: visible + recording → true; visible not recording → false; not visible → false.
- [ ] **Step 3: Run** `swift test`, `swift build` (no warnings), `./Scripts/build-app.sh`.
- [ ] **Step 4: Leave uncommitted.**

## Hand checks (user, on build/TakeOff.app)

1. Gear: launcher stays, Settings appears above it, centered.
2. Click the launcher while Settings is open: Settings stays on top, launcher stays open.
3. Close Settings: launcher takes typing at once; Esc then returns you to the app you were in (it is frontmost).
4. Gear, then click another app's window: both close.
5. Gear, then press the shortcut: launcher closes, Settings stays; close it: focus returns to the previous app.
6. Gear, click Record, press Shift+Cmd+Space: launcher does not toggle; the recorder refuses or records as today.
7. Over a full-screen app: gear opens Settings over it, no Space switch.
8. Settings from the menu bar: unchanged.
