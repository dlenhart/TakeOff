# TakeOff: guidance for Claude

TakeOff is a personal macOS menu bar app launcher (Swift 6.2, macOS 26+, no sandbox). A global shortcut shows a
centred carousel of apps that typing filters. See `README.md` for what it does from the user's side.

## Keep the docs current

**With every feature or behaviour change, update `README.md` and this `CLAUDE.md` before calling the work done.**
- `README.md`: anything a user would notice (keys, settings, menus, windows, files written, requirements).
- `CLAUDE.md`: new modules or boundaries, new rules that the code alone does not make obvious, changed commands.
- Also update the help window text (`Sources/TakeOff/System/HelpText.swift`) when user-visible behaviour changes,
  and `docs/superpowers/PROGRESS.md` at the end of each session.

## Commands

    swift build                    # debug build
    swift test                     # all tests (TakeOffCoreTests + TakeOffTests)
    swift run TakeOff              # run from the terminal (inherits Terminal's permissions; prefer the .app for checks)
    ./Scripts/build-app.sh         # release build -> build/TakeOff.app, ad hoc signed, version from VERSION
    swift Scripts/make-menu-bar-icon.swift   # only after icon.png changes; regenerates MenuBarIconData.swift

- The version lives only in `VERSION`; the build script writes it into the bundle's Info.plist.
- `icon.png` is the app icon source (and the menu bar icon source). Keep it.
- `Spikes/FocusSpike.swift` is the focus spike from before implementation. Keep it; ask before deleting anything.
- Open source under MIT (`LICENSE`); users build from source (ADR 0005). Contributions are welcome (`CONTRIBUTING.md`).
- Git repository (branch `main`, shown on GitHub as TakeOff). The user commits. `.superpowers/` (ledgers, review
  snapshots) is deliberately git-ignored and stays local; `docs/` is committed. Reviews can use `git diff`.

## Structure

Ports and Adapters in two modules (ADR 0001):

- `Sources/TakeOffCore`: Foundation only, never AppKit or Carbon. Matching (`NameMatcher`), ranking (`UsageRanking`),
  slot order (`SlotArrangement`), motion (`CarouselMotion`), one summon's state (`LauncherSession`), opening and
  recording (`LaunchService`), user picks (`ChosenTopApps`), and the four ports in `Ports.swift`.
- `Sources/TakeOff`: the AppKit app.
  - `Applications/`: folder scan, catalog monitor, folder change notifications, `IconCache`, workspace launcher,
    `WorkspaceIconRenderer` (the one place icons are drawn into bitmaps, for both icon stores),
    `HiddenApplicationRule` (which scanned apps are left out).
  - `History/`: `JsonLaunchHistoryRepository` (the only writer of `launch-history.json`).
  - `Launcher/`: the panel, carousel view, presenter (MVP), scroll input, outside-click monitor.
  - `System/`: shortcut, menu bar item and menu, Settings, About, Help, problem reporting, focus handling,
    `LauncherCompanionCoordinator`, `SmallIconStore`, `FileStatus` (`stat` that tells "not there" from errors;
    use it and `POSIXError.fromCode` instead of raw `errno` handling), `WindowPlacement` (pointer screen, centring),
    `MemoryPressureMonitor`.
  - `Constants/`: `AppConstants` (names, data folder and file names, Info.plist keys, bundle layout, app folders,
    SF Symbols), `Layout` (`LauncherLayout`, `WindowLayout`, `MenuBarIconLayout`), `Timing` (durations), and
    `UserText` (every sentence and label the user sees, nested by feature).
  - `CompositionRoot.swift`: wires everything; no singletons.
- Design docs: `docs/architecture/overview.md` and `docs/architecture/decisions/` (ADRs). Per-feature specs and
  plans: `docs/superpowers/specs/`, `docs/superpowers/plans/`. Ledgers with rulings (R-numbers), user decisions
  (D-numbers) and deferred minor findings: `.superpowers/sdd/<date>-<feature>/progress.md`.
- Where work stopped and what is next: `docs/superpowers/PROGRESS.md` (read its top section first).

## Conventions

- One type per file (small private helpers may stay with the type they serve). Return named structs, not tuples.
- Functions stay short and at one level of abstraction; split anything that grows past about 20 lines.

## Constants and text

- No magic numbers or strings in code. Shared values go in `Sources/TakeOff/Constants/`; a value only one type uses
  may stay a named `private static let` beside it. Algorithm constants with a citation (the date maths in
  `HistoryDateText`) stay where they are. The core module keeps its own named constants (it can't see the app's).
- Every user-visible sentence goes in `UserText`. Keep wording changes deliberate: tests pin several messages.
- `AppConstants.Files` names are part of users' data on disk (`ConstantsTests` pins them); never rename them
  without a migration.

## Rules the code does not make obvious

**Focus and windows**
- The launcher is a non-activating panel; TakeOff is an accessory app (`LSUIElement`). `setActivationPolicy(.accessory)`
  returns false when `LSUIElement` already made it accessory; that is not an error.
- The global outside-click monitor also reports the click that activates one of TakeOff's own windows (for example
  the first click into Settings). `OutsideClickMonitor.isClickOnOwnWindow` filters those out; keep both the
  mouse-down monitor and loss of key status as dismiss signals.
- Giving the launcher typing back after a companion window closes must wait for TakeOff's **own deactivation**
  (`FocusHandback.handFocusBackAndAwaitDeactivation`), not for the other app's activation: the
  deactivation arrives about 10 ms later and would steal key status from the launcher.
- Companion windows (Settings, Help, About) go through `LauncherCompanionCoordinator` (Mediator).
  The launcher stays held open until every companion opened from it closes; windows opened from the menu bar float
  above a held launcher without joining the hold. A new companion window must conform to `LauncherCompanionWindow` and join this coordinator.
  How to Use's About button uses `replace(_:with:)`: from the launcher, About joins the hold before Help closes (the
  hold never drops to zero); from the menu, About takes over Help's app to hand focus back to. If About can't appear
  (no screen), Help stays open and About leaves the hold.
- Windows shown from the menu bar menu must not rely on `activate()` succeeding: macOS can refuse it while the menu
  closes (seen in WindowServer's log: no `SetFrontProcessWithInfo` after the menu action), which left the window
  behind the front app. `FocusReturningWindowController.show()` also calls `orderFrontRegardless()` and asks to
  activate again once the menu has gone (`DeferredWork.performLater`).
- `FocusReturningWindowController` builds its window on each show and releases it after close (memory: kept windows
  held ~25 MB of layers). Keep state that must outlive a close (the Settings model, `SmallIconStore`) in the
  controller or its model, never in the window or its views.
- Menu bar click toggling: panel visibility is captured at mouse-down and matched by event timestamp, so the click
  that dismisses the panel does not re-summon it (`MenuBarClick`).
- When choosing the pointer's screen, include the screen's top pixel row (`NSMouseInRect` can miss it).
- Debugging focus: `/usr/bin/log show` (in zsh, `log` is a builtin) with `process == "WindowServer" AND subsystem ==
  "com.apple.SkyLight.processes"` shows when an app really became frontmost.

**Icons**
- The launcher uses `IconCache` (byte limit, one `onIconReady` consumer, prepared icons never evict, redraw only the
  icon named). Settings picker icons use `SmallIconStore`, never `IconCache`.
- The Composition Root ranks the catalog, then calls `icons.prepare` in ranked order; `CatalogMonitor` does not know
  about icons (R25).
- On memory pressure the Composition Root calls `icons.releaseIcons()`; the next summon calls
  `icons.prepareAgainIfReleased()`, which prepares the last ranked list again (otherwise look-ahead would stay off
  until the next rescan).

**Core**
- `LauncherSession.motion` is `private(set)`; call `session.step(...)` and friends, not `session.motion...` (R13).
- A new summon ignores momentum until a gesture begins, except a swipe already under way (R12, D3).
- Picks rank first in the order they were ticked; usage order applies among the rest and when picks are off.
- `GlobalShortcut.replace` registers the new shortcut before removing the old one; replacing with the active one is a no-op.

**History and data**
- History lives in `~/Library/Application Support/TakeOff/launch-history.json` (versioned JSON, ADR 0002), with the
  single-instance lock file beside it. Unreadable history is renamed `launch-history.unreadable-<timestamp>.json`,
  never overwritten; history from a newer version disables saving for the run.
- Preferences (shortcut, chosen top apps) are in `UserDefaults`; launch at login is kept by macOS (`SMAppService`).

## Testing

- Core logic: unit tests in `Tests/TakeOffCoreTests` with fakes for the ports (`LaunchServiceFakes.swift`).
- App target: `Tests/TakeOffTests`; repositories and the folder catalog use temporary folders.
- Panels, menus, focus, the shortcut and launching are checked by hand on `build/TakeOff.app`; give the user a
  list of hand checks at the end of each change.
