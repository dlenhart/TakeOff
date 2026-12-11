# TakeOff: architecture overview

- **Status:** Approved by the user on 2026-11-30, with the light-footprint and menu bar changes included
- **Date:** 2026-11-30
- **Size:** Compact
- **Mockup:** [redacted] (layout B; a throwaway reference, not product code)

## Framing

**Purpose.** Open any Mac app without hunting through the main menu. A user-chosen shortcut shows a
centered carousel over any window. Tab, arrows, horizontal scrolling, and typing all drive it.

**User.** One person on their own Mac.

**Decided by the user**

- Swift
- Layout B: centered carousel with the scrolling feel of the prototype
- Horizontal scroll (Magic Mouse) while hovering, alongside Tab and arrows
- Typing filters; a slim search field
- Esc leaves; no close or minimize controls
- User-configurable shortcut
- Most-used ordering
- Very light: the panel closes immediately on launch or on a click elsewhere, desktop included
- One click on the menu bar icon also summons it
- Ports and Adapters in two modules

**Non-goals.** File, web, or command search; window switching; plugins; sync; prebuilt downloads (users build from source: ADR 0005).

**Anti-goals.** Hunting for an app; a visible delay after the shortcut; losing your place after Esc.

**Assumptions**

| Assumption | If wrong |
|---|---|
| Users build it themselves (ADR 0005) | A prebuilt download is needed; revisit ADR 0005 |
| macOS 26 or later | APIs need availability checks |
| Alternating slot order (stated to the user, no objection) | `SlotArrangement` changes |
| Only launches through TakeOff count | History needs a system-wide observer |
| No seeding from Spotlight in v1, so ordering is alphabetical until history builds | One adapter is added |

## Quality scenarios, ranked

1. **Instant:** shortcut to a visible, typeable panel in under 100 ms with 500 apps indexed. No
   scanning or icon decoding on that path.
2. **Fluid:** no dropped frames while scrolling at the display's refresh rate. A key press during
   momentum wins.
3. **Unobtrusive:** Esc returns keyboard focus to the previous window, including over full-screen
   apps. No privacy permissions.
4. **Testable:** matching, ranking, ordering, and motion are tested with no window, disk, or real clock.
5. **Honest:** every failure the app can detect is visible, and unreadable history is never overwritten.
6. **Light:** while hidden, no timers, polling, or drawing, 0% CPU when nothing changes on disk, and
   under 60 MB of memory. The user asked for "very light"; these numbers are proposals to measure.
   Measured 2026-12-07 (Task 9): 0.0% CPU and a flat 50 MB footprint over 30 minutes idle, after opening every
   window. Instant (1) was not measured: the user judged speed by feel. Fluid (2) was judged by hand ("perfect").

## Findings that shaped the design

Read from the installed SDK (26.5) and this Mac's application folders.

- **Shortcut conflicts are only partly detectable.** `RegisterEventHotKey` reports a conflict only
  when both apps registered exclusively. TakeOff cannot promise to detect every collision.
- **Apps sit in nested folders.** A top-level listing of `/Applications` misses some.
- **Safari is a symbolic link** in `/Applications`, so links must be followed. Its target path may
  change with system updates, so the listed path is stored.
- **Finder lives in `/System/Library/CoreServices`,** beside over 100 internal helpers. It is added
  explicitly and the folder is not scanned.
- **Duplicate bundle IDs are real:** one ID occurs twice on this Mac.

Found during implementation:

- **`activate()` can be refused.** On macOS 14 and later it is a request. From a menu bar menu action, while the
  menu closes, macOS sometimes ignores it (WindowServer logs no `SetFrontProcessWithInfo`), so a window shown that
  way also needs `orderFrontRegardless()`.
- **Kept windows cost memory.** Hidden Settings, Help and About windows held about 25 MB of layers and image
  buffers, so windows are built on each show and released after close.
- **Uninstallers and background helpers sit in nested folders** (Adobe, Topaz). They are hidden from the list.

## Behavior

**Matching.** Case- and diacritic-insensitive. The query must start the name or a word in it.
Name-start matches come first, then word-start matches; usage breaks ties, then name, then path.

**Ranking.** `sum(count * 0.5 ^ (ageInDays / 14))`. The half-life is a starting value to tune.

**Order.** Unfiltered with nine or more apps: #1 centered, #2 one right, #3 one left, #4 two right.
Filtered, or fewer than nine apps: best centered, the rest to the right. Nine or more items loop.
Fewer stop at the ends when scrolled, while Tab and arrows still wrap. Order is frozen during a summon.

**Input**

| Input | Result |
|---|---|
| Tab, Right / Shift-Tab, Left | Move one |
| Horizontal scroll over the panel | Move continuously, then snap; mostly vertical movement is ignored |
| Text | Filter and reset to the best match |
| Return, or click an icon | Hide the panel immediately, then open the app or bring it forward |
| Esc, the shortcut again, or any click outside, desktop included | Dismiss immediately |
| Click the menu bar icon | Summon, or dismiss if open |
| Right-click or Control-click the menu bar icon | Menu: settings, problems, Rescan, Quit |

Hover never selects. While an input method is composing text, it receives keys first, Esc included.
Every summon starts with an empty query, on the display holding the pointer. With Reduce Motion on,
moves and snaps jump.

**Closing.** Dismissing hides the panel at once, with no animation and without waiting for the app to
open. The process stays resident to hear the shortcut. A failed launch is reported in an alert.

**Settings.** The menu bar item's secondary menu leads to the shortcut, launch at login (off by default), current problems,
and Quit. Initial shortcut: Cmd+Shift+Space. Shortcuts are one key plus Cmd, Control, or Option.

**Companion windows.** Settings, How to Use and About open above the launcher. Opened from the launcher (gear,
ⓘ, or How to Use's About button), they hold it open until the last one closes, then give it typing back; opened
from the menu bar, they float above a held launcher without joining the hold, and closing them returns focus to
the app the user came from.

**Listed apps.** Apps whose name contains "uninstall", or whose Info.plist sets `LSBackgroundOnly`, are left out,
search included. Apps inside other apps' bundles are never listed.

## Modules

### `TakeOffCore`: Swift package, Foundation only

| Module | Responsibility |
|---|---|
| `InstalledApplication` | Identifies one app by bundle ID, path, and display name |
| `LaunchHistory` | Counts launches per app per day |
| `UsageRanking` | Scores apps from history at a given date |
| `NameMatcher` | Selects the apps a query matches |
| `SlotArrangement` | Assigns ranked apps to carousel positions |
| `CarouselMotion` | Computes the fractional position from steps and scroll events |
| `LauncherSession` | Holds the state of one summon |
| `LaunchService` | Opens an app through the ports and records the success |
| `Ports` | Declares what the core needs from outside |

### `TakeOff`: application target

| Module | Responsibility |
|---|---|
| `LauncherPresenter` | Translates between view events and the session |
| `LauncherPanel` | Draws the carousel and search field in a non-activating AppKit panel |
| `FolderApplicationCatalog` | Reads installed apps from the known folders |
| `CatalogMonitor` | Keeps the in-memory catalog current |
| `IconCache` | Supplies decoded icons; empties itself under memory pressure |
| `HiddenApplicationRule` | Decides which scanned apps are left out |
| `MemoryPressureMonitor` | Reports macOS memory-pressure warnings |
| `WorkspaceApplicationLauncher` | Opens apps through `NSWorkspace` |
| `JsonLaunchHistoryRepository` | Persists launch history |
| `SystemDateProvider` | Reads the system clock |
| `GlobalShortcut` | Registers the shortcut with macOS |
| `MenuBarItem` | Offers a click to summon, with a secondary menu |
| `OutsideClickMonitor` | Reports clicks outside the panel while it is open |
| `Settings` | Owns user preferences |
| `SettingsWindow`, `HelpWindow`, `AboutWindow` | Companion windows, built on each show and released on close |
| `FocusReturningWindowController` | Base for the companion windows: shows, floats, and hands focus back |
| `LauncherCompanionCoordinator` | Keeps the launcher held while companion windows opened from it are open |
| `SmallIconStore` | Picker icons for Settings, kept for the whole run |
| `ProblemReporter` | Shows failures to the user |
| `CompositionRoot` | Wires everything at startup |

The modules are grouped in folders: `Applications/`, `History/`, `Launcher/`, `System/`, `Appearance/` and `Constants/`. The
`Launcher/` folder grew from the planned 5 files to 15 (geometry, scroll input and phase decisions, key commands,
screen selection, settle timer and others split out to keep each type small).

## Dependencies

Arrows mean "depends on". `CompositionRoot` depends on every module and is omitted.

```mermaid
graph TD
  Panel[LauncherPanel] --> Presenter[LauncherPresenter]
  Presenter --> Session[LauncherSession]
  Presenter --> Service[LaunchService]
  Presenter --> Monitor[CatalogMonitor]
  Presenter --> Problems[ProblemReporter]
  MenuBar[MenuBarItem] --> Presenter
  MenuBar --> Settings
  MenuBar --> Monitor
  MenuBar --> Problems
  Presenter --> Outside[OutsideClickMonitor]
  Panel --> Icons[IconCache]
  Monitor --> Ports
  Monitor --> Problems
  Settings --> Shortcut[GlobalShortcut]
  Settings --> Problems
  Catalog[FolderApplicationCatalog] --> Ports
  Workspace[WorkspaceApplicationLauncher] --> Ports
  Json[JsonLaunchHistoryRepository] --> Ports
  Date[SystemDateProvider] --> Ports
  subgraph TakeOffCore
    Session --> Matcher[NameMatcher]
    Session --> Slots[SlotArrangement]
    Session --> Motion[CarouselMotion]
    Session --> Ranking[UsageRanking]
    Service --> Ports
    Service --> History[LaunchHistory]
    Ranking --> History
    Ranking --> App[InstalledApplication]
    Matcher --> App
    Slots --> App
    History --> App
    Ports --> History
  end
```

`CatalogMonitor` does not know about icons (R25): the Composition Root receives each snapshot, ranks it, then calls
`IconCache.prepare` in ranked order, because only ranked order lets the top apps' icons load first. The companion
windows, `LauncherCompanionCoordinator`, `HiddenApplicationRule` and `MemoryPressureMonitor` are left out of the
diagram; the Composition Root wires them.

`TakeOffCore` never imports AppKit or Carbon. The shortcut callback reaches the presenter through a
closure supplied by `CompositionRoot`; view updates reach the panel the same way, so there are no cycles.

## Data ownership

| Data | Only writer | Stored |
|---|---|---|
| Launch history in memory | `LaunchService` | No |
| History file | `JsonLaunchHistoryRepository` | Application Support, versioned JSON |
| Preferences | `Settings` | `UserDefaults` |
| Catalog snapshot | `CatalogMonitor` | No |
| Icons | `IconCache` | No |
| Session state | `LauncherSession` | No |

## Contracts

All four ports are defined by `TakeOffCore`.

| Port | Operation | Validates | Throws |
|---|---|---|---|
| `ApplicationCatalog` | `loadApplications() async` returns apps plus skipped locations | Non-empty ID, name, and path; one entry per resolved path | `CatalogUnavailable` when nothing can be read |
| `ApplicationLauncher` | `open(application) async` | Bundle still exists at its path | `ApplicationMissing`, `LaunchRejected` |
| `LaunchHistoryRepository` | `load()`, `save(history)` | Schema version, positive counts, valid dates | `HistoryUnreadable`, `HistoryFromNewerVersion`, `HistoryUnwritable` |
| `DateProvider` | `currentDate` | None | Never |

- `LaunchHistory` rejects non-positive counts itself, so a faulty repository cannot corrupt ranking.
- `CarouselMotion` accepts `step`, `gestureBegan`, `scrolled`, `momentumScrolled`, and `settle`. It
  rejects non-finite values. After `step`, momentum is ignored until the next `gestureBegan`.
- `GlobalShortcut.replace` registers the new shortcut before removing the old one, so a failure
  leaves the old one working. It throws `ShortcutUnavailable`.

## Interaction style

Direct calls on the main actor by default. Four exceptions:

| Asynchronous work | Buys | Ordering, duplicates, partial failure |
|---|---|---|
| Folder scan | Instant summon | One at a time; a change during a scan queues one rescan; results apply on the next summon |
| Folder change notification | New apps appear without polling | Bursts collapse into one rescan |
| Icon decoding | Instant and fluid | Keyed by app; a generic icon shows until ready |
| Opening an app | A responsive main thread | Session closes first, so Return cannot fire twice; launch is recorded only on success |

Saves are synchronous after the panel hides; the file is small. Writes are atomic.

## Pattern ledger

| Pattern | Where | Force that requires it | What it costs | Simpler option it beat |
|---|---|---|---|---|
| Ports and Adapters | Core and app split | Testable | Four protocols | Single-target MVVM |
| Repository | Launch history | Testable; standing layering preference | One protocol | File access in `LaunchService` |
| Adapter | OS-facing modules | App sources are likely to change; Testable | Thin wrappers | Calling macOS from the core |
| Service Layer | `LaunchService` | Honest: record only after success | One type | Logic in the presenter |
| Model-View-Presenter | Panel and presenter | Look is likely to change; Testable | One mediator | Logic in the view |
| Composition Root | Startup | Testable: dependencies are passed in | One wiring file | Singletons |
| Mediator | `LauncherCompanionCoordinator` | Several windows decide together when the launcher may close | One type | Each window tracking the others |
| Template Method | `FocusReturningWindowController` | Settings, Help and About share showing, floating and focus hand-back | One base class | Copying the logic three times |

Left out: Strategy for ranking and matching (one variant each), Observer or event bus (closures
suffice), and Unit of Work (one aggregate, one file).

## Stress results

### Scenarios

| Scenario | Result on paper |
|---|---|
| Instant | Pass: catalog, history, icons, and panel are already in memory. Not measured (user's choice); feels instant |
| Fluid | Pass: one position updates layer transforms for at most nine icons. Judged by hand: smooth |
| Unobtrusive | Pass: focus return verified by hand, including over full-screen apps and on a second display |
| Testable | Pass: core behavior needs only fakes for four ports |
| Light | Pass: measured 0.0% CPU and 50 MB idle (2026-12-07), after windows were released on close |
| Honest | Pass, except non-exclusive shortcut collisions, which macOS does not report |

### Likely changes

| Change | Touches |
|---|---|
| Carousel look | `LauncherPanel` |
| Motion feel | `CarouselMotion` |
| Ranking formula | `UsageRanking` |
| Slot order | `SlotArrangement` |
| Match rules | `NameMatcher` |
| Another app location | `FolderApplicationCatalog` |
| Hidden or pinned apps | `Settings`, `LauncherSession` (pinned shipped as chosen top apps; hidden is automatic via `HiddenApplicationRule`, a picker is a planned extension) |

### Failures

| Failure | Surfaces in | User sees |
|---|---|---|
| Shortcut registration fails | `GlobalShortcut` | Alert; menu bar warning; old shortcut kept if there was one |
| Shortcut silently shared with another app | Not detectable | Settings and the README tell the user to try the new shortcut after recording it |
| Scan slow at startup | `CatalogMonitor` | "Loading apps" in the panel |
| One folder unreadable | Catalog | Other apps, plus a menu bar warning naming it. A folder that does not exist is normal |
| Whole scan fails | `CatalogMonitor` | Previous list and an alert, or an error panel if there is none |
| Malformed app bundle | Catalog | App skipped and listed under menu bar problems |
| Folder notifications fail to start | `CatalogMonitor` | Menu bar warning with a Rescan command |
| App removed since the scan | Launcher | Alert naming it; rescan; nothing recorded |
| macOS refuses or delays a launch | Launcher | Alert on refusal; a slow launch just opens late, as from the Dock |
| Icon unavailable | `IconCache` | Generic icon |
| Memory pressure | `IconCache` | Icons are dropped and load again on the next summon |
| macOS refuses to activate TakeOff | Companion windows | Window still comes to the front; it may need a click to take typing |
| History unreadable | Repository | File renamed with a timestamp, alert gives its path, ordering restarts. If the rename fails, saving is disabled |
| History from a newer version | Repository | Alert; file untouched; saving disabled this run |
| History cannot be saved | Repository | Alert once, menu bar warning until a save succeeds; counts kept in memory |
| Clock moves backward | `UsageRanking` | Future days count as age zero |
| Core invariant violated | Core | Crash with a message: a programming error |

### Edge cases

| Case | Handling |
|---|---|
| Empty | No apps or no matches shows a message; Return does nothing |
| Duplicate | Same resolved path is merged; same bundle ID at two paths stays separate, with the folder shown under the name |
| Concurrent | A second TakeOff copy says one is running and quits, so the file has one writer |
| Interrupted | Atomic replacement leaves the old or new history file; at most the last launch is lost |
| Unauthorized | No permissions requested; folder denial is handled above |
| Far larger | 5,000 apps: matching is linear, only visible icons are drawn |
| Display unplugged or Space changed while open | Panel dismisses |
| Device without swipe phases | Each event moves the carousel; it snaps after a short pause |
| Swipe without momentum | Panel snaps if no momentum event follows shortly |

## Deployment

Open source (MIT): each user builds the app with `Scripts/build-app.sh` (ad hoc signed) and copies it to
`/Applications`. Rollback: quit, restore the previous copy, reopen. An
older copy refuses newer history rather than overwriting it. A crash is noticed by the missing menu
bar item; macOS writes the crash report. No telemetry.

## Testing seams

Tests are written after implementation.

| Part | Verified by | Seam that makes it possible |
|---|---|---|
| `NameMatcher`, `UsageRanking`, `SlotArrangement` | Unit tests | Pure values; date passed in |
| `CarouselMotion` | Unit tests of event sequences | No window or clock |
| `LauncherSession` | Unit tests | Pure values |
| `LaunchService` | Unit tests | Fakes for the launcher, repository, and date |
| `LauncherPresenter` | Unit tests | Closures in place of the panel |
| `CatalogMonitor` | Unit tests | Fake catalog, manual change signal |
| `JsonLaunchHistoryRepository` | Integration tests | Directory passed in |
| `FolderApplicationCatalog` | Integration tests | Root folders passed in |
| Panel, menu bar item, shortcut, outside clicks, focus, launching | By hand | None |

**Manual checks**

1. Type in a document, summon, press Esc, and keep typing. Text lands where you left off.
2. Repeat over a full-screen app, on a second display, and on another Space.
3. Swipe, flick, and press Tab during momentum.
4. Open an app that is closed, running, hidden, and minimized.
5. Compose text with an input method in the search field.
6. Turn on Reduce Motion and repeat step 3.
7. Change the shortcut, including to one another app uses.
8. Confirm macOS never asks for a privacy permission.
9. Measure shortcut-to-panel time and scrolling frames in Instruments (dropped by the user in Task 9; judged by feel).
10. Dismiss by clicking the desktop, another window, and the Dock.
11. Click the menu bar icon to summon, again to dismiss, and right-click for the menu.
12. Leave TakeOff hidden and check CPU and memory in Activity Monitor.

Task 9's checklist, with every result, is `docs/superpowers/plans/2026-12-07-task-9-acceptance.md`.

## Open questions

All answered. The first three were resolved with the focus spike (`Spikes/FocusSpike.swift`) before other
implementation and confirmed by hand in Task 9:

1. Does a non-activating panel take typing and return focus correctly over full-screen apps on macOS 26?
   **Yes.**
2. Does `NSWorkspace` reliably bring an app forward when TakeOff itself was never active? **Yes.**
3. Do a mouse-only global monitor and loss of key status catch every outside click, desktop included,
   without a permission, and without a menu bar click dismissing and then instantly re-summoning?
   **Yes**, with two additions: clicks on TakeOff's own windows are filtered out, and menu bar clicks are matched by
   event timestamp (`MenuBarClick`).
4. Should uninstallers and helper apps found in nested folders be hidden? **Yes** (user, 2026-12-07): apps named
   "uninstall" and apps with `LSBackgroundOnly` are hidden everywhere, search included. A Settings picker for
   hiding any app is a later idea.
5. Do the 14-day half-life and 90-points-per-icon scroll distance feel right in daily use? **Yes** (user,
   2026-12-07); both are kept.

## Rulings

Implementation decisions made during the build are recorded as rulings (R-numbers) in the local ledgers under
`.superpowers/sdd/` (git-ignored). The ones that shape the design:

- **R2:** one malformed bundle is reported but never blocks the catalog update.
- **R12:** a new summon ignores momentum until a gesture begins.
- **R15, R17, R21:** history is set aside only when its contents were read and found invalid; any other load
  error disables saving for the run; a symbolic link at the history path is refused.
- **R25:** the Composition Root ranks, then prepares icons; `CatalogMonitor` knows nothing about icons.
- **R28, R31:** icons decode one at a time in ranked order up to a byte limit; only requested icons evict others.

## Decisions

- [0001: Separate the core with Ports and Adapters](decisions/0001-ports-and-adapters.md)
- [0002: Store daily launch counts by bundle ID and path](decisions/0002-launch-history-format.md)
- [0003: Build a native, unsandboxed, personal app](decisions/0003-native-unsandboxed-app.md) (superseded by 0005)
- [0004: Include apps that have no bundle identifier](decisions/0004-apps-without-bundle-identifiers.md)
- [0005: Publish the source; everyone builds their own copy](decisions/0005-open-source-built-from-source.md)
