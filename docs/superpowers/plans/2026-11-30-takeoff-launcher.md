# TakeOff Launcher Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (or
> superpowers:subagent-driven-development if the user chose it). Steps use checkbox (`- [ ]`) syntax.
> **User rules override skill defaults:** implement first and test after (no TDD), never commit, no
> browser or visual automation, and stop and discuss when something unforeseen appears.

**Goal:** A very light macOS launcher, summoned by shortcut or menu bar icon, that opens any app from a scrolling carousel.

**Architecture:** Ports and Adapters. `TakeOffCore` holds all logic and imports only Foundation. `TakeOff` holds the AppKit panel, the macOS adapters, and the Composition Root.

**Tech Stack:** Swift 6, AppKit, SwiftUI (settings only), Carbon hotkeys, ServiceManagement, Swift Testing, Swift Package Manager.

**Spec:** `docs/architecture/overview.md` and `docs/architecture/decisions/`

## Global Constraints

- macOS 26 or later; Swift 6 language mode; no third-party dependencies.
- `TakeOffCore` never imports AppKit or Carbon.
- No privacy permissions: no event tap and no keyboard monitor.
- Summon to typeable panel under 100 ms with 500 apps. No scanning or icon decoding on that path.
- Hidden: no timers, polling, or drawing; 0% CPU when nothing changes on disk; under 60 MB.
- Errors are thrown exceptions. No result types, no silent recovery.
- Public declarations have doc comments. Booleans start with `is` or `has`. No abbreviations.
- Everything in `TakeOff` is `@MainActor` except folder scanning and icon decoding.

## Review Focus

- A query of only spaces: shows every app, as an empty query does. (Task 3)
- Typing during momentum: leftover momentum does not move the new results. (Task 3)
- Return or Tab with zero matches: nothing happens and nothing crashes. (Task 3)
- A temporarily unreadable folder: apps missing from that scan keep their history. (Task 4)
- Return pressed twice quickly: the app opens once and counts once. (Task 7)

## File Structure

One package, two targets. A script bundles the executable into `TakeOff.app`, so no Xcode project file
has to be maintained; Xcode opens `Package.swift` directly.

```
Package.swift
Resources/Info.plist                  LSUIElement, bundle ID local.takeoff.launcher
Scripts/build-app.sh                  release build, bundle, ad hoc signature -> build/TakeOff.app
Sources/TakeOffCore/                    one file per core module, plus Ports.swift
Sources/TakeOff/Launcher/               LauncherPresenter, LauncherPanel, CarouselView,
                                      CarouselGeometry, OutsideClickMonitor
Sources/TakeOff/Applications/           FolderApplicationCatalog, CatalogMonitor,
                                      FolderChangeNotifier, IconCache, WorkspaceApplicationLauncher
Sources/TakeOff/History/                JsonLaunchHistoryRepository, SystemDateProvider
Sources/TakeOff/System/                 MenuBarItem, GlobalShortcut, Settings, SettingsView, ProblemReporter
Sources/TakeOff/CompositionRoot.swift, main.swift
Tests/TakeOffCoreTests/, Tests/TakeOffTests/
```

---

### Task 1: Focus spike (gates everything else)

**Files:** Create `Spikes/FocusSpike.swift`, kept as a manual test piece (user decision).

Answers open questions 1 to 3 of the overview. No tests.

- [ ] **Step 1: Write the spike.** One file with an accessory `NSApplication`: a menu bar item and a
  Carbon hotkey (Cmd+Shift+Space) toggling a borderless `.nonactivatingPanel` that can become key,
  with `.canJoinAllSpaces` and `.fullScreenAuxiliary`. It holds a text field and an "Open Safari"
  button that hides the panel and then calls `NSWorkspace.openApplication` with `activates = true`.
  It hides on Esc, on losing key status, and on a global **mouse-down** monitor. Each event and
  scroll phase is printed.
- [ ] **Step 2: Build it.** `swiftc Spikes/FocusSpike.swift -o "$TMPDIR/focus-spike"` prints no errors.
- [ ] **Step 3: The user runs it and reports** each result:
  1. Type in a document, summon, type, Esc, keep typing: text lands back in the document.
  2. The same over a full-screen app and on a second Space.
  3. Click the desktop (with Finder active and not active), another window, and the Dock: it hides.
  4. Click the menu bar icon while open: it hides and stays hidden.
  5. Open Safari while running, hidden, and minimized: it comes forward each time.
  6. Swipe on the Magic Mouse: gesture and momentum phases print.
  7. macOS asks for no permission.
- [ ] **Step 4: Decide.** All pass: keep the spike and continue. Any failure: **stop and discuss**,
  because it may supersede ADR 0003.

---

### Task 2: Package, app identity, matching, ranking, and order

**Files:** Create `Package.swift`; `InstalledApplication.swift`, `LaunchHistory.swift`,
`UsageRanking.swift`, `NameMatcher.swift`, `SlotArrangement.swift` in `Sources/TakeOffCore/`; a
placeholder `Sources/TakeOff/main.swift`; matching test files.

**Interfaces, produces:**

```swift
public struct ApplicationIdentity: Hashable, Codable, Sendable { bundleIdentifier: String; path: String }
public struct InstalledApplication: Hashable, Sendable { identity: ApplicationIdentity; name: String }
public struct LaunchDay: Hashable, Comparable, Sendable { daysSinceEpoch: Int; init(date: Date) }  // UTC
public enum LaunchHistoryError: Error { case nonPositiveCount }
public struct LaunchHistory: Equatable, Sendable {
  public init()
  public mutating func add(_ count: Int, for: ApplicationIdentity, on: LaunchDay) throws
  public func counts(for: ApplicationIdentity) -> [LaunchDay: Int]
  public var identities: Set<ApplicationIdentity> { get }
  public func pruned(before: LaunchDay) -> LaunchHistory
  public func reconciled(with: [InstalledApplication]) -> LaunchHistory   // inheritance rule, ADR 0002
}
public enum UsageRanking {
  public static func scores(for: [InstalledApplication], history: LaunchHistory, date: Date) -> [ApplicationIdentity: Double]
}
public enum NameMatcher {   // also owns the final sort: match quality, score, name, path
  public static func matches(query: String, in: [InstalledApplication], scores: [ApplicationIdentity: Double]) -> [InstalledApplication]
}
public struct CarouselLayout: Equatable, Sendable { applications: [InstalledApplication]; isLooping: Bool }
public enum SlotArrangement {   // index 0 is always the centered item
  public static func arrange(_ ranked: [InstalledApplication], isFiltered: Bool) -> CarouselLayout
}
```

- [ ] **Step 1: Create the package** with library `TakeOffCore`, executable `TakeOff` depending on it, and
  two test targets. `swift build` ends with `Build complete!`.
- [ ] **Step 2: Implement the five files.** Half-life 14 days; future days have age zero. A word
  starts after any non-alphanumeric character. Queries are trimmed and folded for case and diacritics.
  Unfiltered with nine or more: ranks 1, 2, 4, 6, … then the odd ranks descending to 3.
- [ ] **Step 3: Write the tests.**

```swift
// UsageRanking
#expect(score(count: 4, ageInDays: 0) == 4)
#expect(abs(score(count: 4, ageInDays: 14) - 2) < 1e-9)
#expect(score(count: 4, ageInDays: -3) == 4)
// NameMatcher
#expect(names(matching: "c") == ["Calendar", "Visual Studio Code"])   // despite Code scoring higher
#expect(names(matching: "CAFÉ") == names(matching: "cafe"))
#expect(names(matching: "ode").isEmpty)
// SlotArrangement, ranked a...i
#expect(order(unfiltered: "abcdefghi") == "abdfhigec" && isLooping)
#expect(order(filtered: "abcdefghi") == "abcdefghi" && isLooping)
#expect(order(unfiltered: "abcdefgh") == "abcdefgh" && !isLooping)
#expect(order(unfiltered: "") == "")
// LaunchHistory
#expect(throws: LaunchHistoryError.nonPositiveCount) { try history.add(0, for: app, on: day) }
#expect(reconciled(missing: old, soleCandidate: moved).counts(for: moved) == oldCounts)
#expect(reconciled(missing: old, candidates: [first, second]) == original)
#expect(reconciled(missing: old, candidateWithOwnHistory: moved) == original)
```

- [ ] **Step 4: Run** `swift test`. All pass.

---

### Task 3: Motion and session

**Files:** Create `CarouselMotion.swift`, `LauncherSession.swift` in `Sources/TakeOffCore/`, with tests.

**Interfaces, produces:**

```swift
public enum CarouselMotionError: Error { case nonFiniteDelta }
public struct CarouselMotion: Sendable {
  public static let pointsPerItem = 90.0
  public init(itemCount: Int, isLooping: Bool)
  public private(set) var position: Double        // unbounded when looping
  public var selectedIndex: Int? { get }          // nil when empty
  public mutating func step(_ direction: Int)
  public mutating func gestureBegan()
  public mutating func scrolled(byPoints: Double) throws
  public mutating func momentumScrolled(byPoints: Double) throws
  public mutating func settle()                   // rounds to the nearest item
  public mutating func ignoreMomentum()
}
public struct LauncherSession: Sendable {
  public init(applications: [InstalledApplication], scores: [ApplicationIdentity: Double])
  public private(set) var query: String
  public private(set) var layout: CarouselLayout
  public var motion: CarouselMotion
  public var selectedApplication: InstalledApplication? { get }
  public mutating func updateQuery(_ text: String)  // fresh motion at 0, momentum ignored
}
```

- [ ] **Step 1: Implement both.** `step` rounds first, then moves. Non-looping `step` wraps and
  non-looping scroll clamps. `step` ignores momentum until the next `gestureBegan`.
- [ ] **Step 2: Write the tests.**

```swift
// CarouselMotion
#expect(scrolling(points: 135, items: 20, isLooping: true).position == 1.5)
#expect(scrolling(points: -90, items: 20, isLooping: true).selectedIndex == 19)
#expect(scrolling(points: 9_000, items: 3, isLooping: false).position == 2)
#expect(stepping(-1, items: 3, isLooping: false).selectedIndex == 2)
#expect(afterStepThenMomentum(points: 900).position == 1)
#expect(afterStepThenGestureThenMomentum(points: 90).position == 2)
#expect(throws: CarouselMotionError.nonFiniteDelta) { try motion.scrolled(byPoints: .nan) }
#expect(CarouselMotion(itemCount: 0, isLooping: false).selectedIndex == nil)
// LauncherSession (Review Focus)
#expect(session(query: "   ").layout == session(query: "").layout)
#expect(afterTypingThenMomentum(points: 900).motion.position == 0)
#expect(afterTab(query: "zz").selectedApplication == nil)
```

- [ ] **Step 3: Run** `swift test`. All pass.

---

### Task 4: Ports and launch service

**Files:** Create `Ports.swift`, `LaunchService.swift` in `Sources/TakeOffCore/`, with tests.

**Interfaces, produces:**

```swift
public struct CatalogSnapshot: Equatable, Sendable { applications: [InstalledApplication]; skippedLocations: [String] }
public enum CatalogError: Error { case unavailable }
public enum LaunchError: Error { case applicationMissing(name: String), launchRejected(name: String, reason: String) }
public enum HistoryError: Error {
  case unreadable(movedTo: String?)   // nil: could not be moved aside
  case fromNewerVersion(Int)
  case unwritable(reason: String)
}
public protocol ApplicationCatalog: Sendable { func loadApplications() async throws -> CatalogSnapshot }
@MainActor public protocol ApplicationLauncher { func open(_: InstalledApplication) async throws }
@MainActor public protocol LaunchHistoryRepository { func load() throws -> LaunchHistory; func save(_: LaunchHistory) throws }
public protocol DateProvider: Sendable { var currentDate: Date { get } }
@MainActor public final class LaunchService {
  public init(launcher: any ApplicationLauncher, repository: any LaunchHistoryRepository, dateProvider: any DateProvider)
  public func loadHistory() throws
  public func launch(_: InstalledApplication) async throws
  public func reconcile(with: CatalogSnapshot)    // does nothing when skippedLocations is non-empty
  public func scores(for: [InstalledApplication]) -> [ApplicationIdentity: Double]
}
```

- [ ] **Step 1: Implement both files.** `loadHistory` rethrows after starting empty. For
  `fromNewerVersion` and `unreadable(movedTo: nil)` it also disables saving for this run. `launch`
  opens, records, prunes days older than 180, then saves. Reconciled history is written with the
  next launch.
- [ ] **Step 2: Write the tests,** with fakes for the three ports.

```swift
@Test func successfulLaunchIsRecordedAndSaved()         // count 1, one save
@Test func failedLaunchIsNotRecorded()                  // throws; scores unchanged, zero saves
@Test func failedSaveThrowsButKeepsTheCount()           // unwritable thrown; score is 1
@Test func newerHistoryDisablesSaving()                 // zero saves after a launch
@Test func unmovableHistoryDisablesSaving()             // zero saves after a launch
@Test func movedAsideHistoryStillAllowsSaving()         // one save after a launch
@Test func unreadableFolderDoesNotMoveHistory()         // Review Focus: scores unchanged
@Test func daysOlderThan180ArePrunedOnSave()            // 181 gone, 180 kept
```

- [ ] **Step 3: Run** `swift test`. All pass.

---

### Task 5: History and date adapters

**Files:** Create `Sources/TakeOff/History/*`, with integration tests.

**Interfaces, produces:** `JsonLaunchHistoryRepository(directory: URL)`, `SystemDateProvider()`.

File `launch-history.json`, schema fixed by ADR 0002:

```json
{"version": 1, "applications": [{"bundleIdentifier": "com.apple.Safari", "path": "/Applications/Safari.app", "launches": {"2026-11-30": 3}}]}
```

- [ ] **Step 1: Implement.** A missing file loads as empty history. Read `version` before the rest.
  Unreadable files are renamed `launch-history.unreadable-<UTC timestamp>.json`. Writes are atomic.
- [ ] **Step 2: Write the tests** against a temporary directory: round trip preserves equality;
  missing file is empty; malformed JSON, a zero count, and an invalid date each throw
  `unreadable(movedTo:)` with the original bytes preserved there; version 2 throws
  `fromNewerVersion(2)` and leaves the bytes unchanged; a read-only directory throws `unwritable`.
- [ ] **Step 3: Run** `swift test`. All pass.

---

### Task 6: Application adapters

**Files:** Create `Sources/TakeOff/Applications/*` and `Sources/TakeOff/System/ProblemReporter.swift`, with tests.

**Interfaces, produces:**

```swift
enum Problem: Hashable { case shortcut, catalog, skippedLocations, folderNotifications, history, launch, internalFault }
@MainActor final class ProblemReporter {
  init(presentAlert: @escaping (String) -> Void)
  func report(_: Problem, message: String, isAlert: Bool)   // replaces any message of that kind
  func resolve(_: Problem)
  private(set) var messages: [Problem: String]
}
struct FolderApplicationCatalog: ApplicationCatalog {
  init(roots: [URL], individualApplications: [URL])
  static let standard: FolderApplicationCatalog
}
final class FolderChangeNotifier { init(roots: [URL]); func start(onChange: @escaping @MainActor () -> Void) throws }
@MainActor final class IconCache {
  func icon(for: ApplicationIdentity) -> NSImage           // generic until decoded
  func prepare(_: [InstalledApplication])
  var onIconReady: ((ApplicationIdentity) -> Void)?
}
@MainActor final class CatalogMonitor {
  enum State { case loading, ready(CatalogSnapshot), failed }
  init(catalog: any ApplicationCatalog, icons: IconCache, problems: ProblemReporter, onSnapshot: @escaping (CatalogSnapshot) -> Void)
  private(set) var state: State
  func rescan()
}
@MainActor final class WorkspaceApplicationLauncher: ApplicationLauncher
```

- [ ] **Step 1: Implement.** Roots: `/Applications`, `/System/Applications`, `~/Applications`, searched
  three levels deep without entering `.app` bundles, following links but storing listed paths, plus
  Finder. Names come from `FileManager.displayName` without `.app`. Skip hidden entries. Folder
  changes coalesce over two seconds. Icons are decoded once at 128 points and 2x scale, held in an
  `NSCache` limited to 24 MB, beginning with the top 20. After a failed rescan, keep the last `ready` state.
- [ ] **Step 2: Write the tests** with a temporary tree: a nested app is found; an app inside an app is
  not; a symbolic link keeps its listed path; link and target together yield one entry; two apps with
  one ID yield two; a bundle with no ID is reported in `skippedLocations`; an unreadable folder is
  reported; a missing root is not; all roots unreadable throws `CatalogError.unavailable`. For
  `CatalogMonitor`: two rescans requested during a scan produce exactly one more; a failure after
  success keeps the old snapshot and alerts.
- [ ] **Step 3: Run** `swift test`. All pass.

---

### Task 7: Presenter, panel, and outside clicks

**Files:** Create `Sources/TakeOff/Launcher/*`, with presenter and geometry tests.

**Interfaces, produces:**

```swift
enum LauncherContent: Equatable { case loading, noApplications, noMatches, catalogFailed, carousel(LauncherSession) }
@MainActor final class OutsideClickMonitor {
  init(install: @escaping (@escaping () -> Void) -> Void, remove: @escaping () -> Void)
  func start(onClick: @escaping () -> Void); func stop()
}
@MainActor final class LauncherPresenter {
  init(service: LaunchService, catalog: CatalogMonitor, problems: ProblemReporter, outsideClicks: OutsideClickMonitor)
  var onShow: ((LauncherContent) -> Void)?
  var onUpdate: ((LauncherContent, _ isAnimated: Bool) -> Void)?
  var onHide: (() -> Void)?
  private(set) var isOpen: Bool
  func toggle(); func dismiss(); func openSelected(); func open(_: InstalledApplication)
  func step(_: Int); func updateQuery(_: String)
  func gestureBegan(); func scrolled(byPoints: Double); func momentumScrolled(byPoints: Double); func settle()
}
enum CarouselGeometry { static func place(offset: Double) -> (horizontalOffset: Double, size: Double, opacity: Double) }
```

`LauncherSession` gains `Equatable` (as does `CarouselMotion`) in this task.

- [ ] **Step 1: Implement the presenter.** `open` calls `onHide` **before** starting the launch, and
  does nothing when not open. Launch errors alert; `applicationMissing` also rescans;
  `HistoryError.unwritable` alerts once and stays a menu bar warning until a save succeeds.
- [ ] **Step 2: Implement the panel** to the prototype's measurements: 900 × 290 points, corner radius
  28; icon sizes 128, 88, 72, 56, 40 at center offsets 0, 132, 236, 324, 396, linearly interpolated;
  opacity `min(1, 4 - distance)`; 150 ms ease-out for steps and snaps, none while scrolling or with
  Reduce Motion. Name beneath, search pill below it. Draw only icons with distance under 4, as
  `CALayer`s updated without implicit animation. Duplicate names also show their folder.
- [ ] **Step 3: Implement input.** Keys map through the text field's `doCommandBy`, so an input method
  composing text gets them first. Scroll phases call the matching presenter method. Ignore events with
  `abs(deltaX) <= abs(deltaY)`. `settle` fires when momentum ends, when no momentum follows a gesture
  within 50 ms, or 110 ms after the last phaseless event; these timers exist only while open. Swiping
  toward the left advances, matching the prototype under the user's scroll direction setting.
- [ ] **Step 4: Implement closing.** Dismiss on Esc, outside click, losing key status, Space change, or
  screen change. Open on the screen holding the pointer. Hide without animation.
- [ ] **Step 5: Write the tests.**

```swift
@Test func hidesBeforeTheLauncherIsCalled()         // events == ["hide", "open"]
@Test func returnTwiceOpensOnce()                   // Review Focus: one open, count 1
@Test func returnWithNoMatchesDoesNothing()         // still open, zero opens
@Test func outsideClickDismisses()                  // monitor stopped, launcher not called
@Test func toggleWhileOpenDismisses()
@Test func everySummonStartsEmptyAndCentered()      // query "", position 0
@Test func catalogChangeWhileOpenDoesNotReorder()
@Test func loadingCatalogShowsLoading()
@Test func missingApplicationAlertsAndRescans()
#expect(CarouselGeometry.place(offset: 0.5) == (66, 108, 1))
#expect(CarouselGeometry.place(offset: -4).opacity == 0)
```

- [ ] **Step 6: Run** `swift test`. All pass.

---

### Task 8: Shortcut, settings, menu bar item, and app bundle

**Files:** Create the rest of `Sources/TakeOff/System/`, `CompositionRoot.swift`, `main.swift`,
`Resources/Info.plist`, `Scripts/build-app.sh`, with tests.

**Interfaces, produces:**

```swift
struct Shortcut: Codable, Equatable { keyCode: UInt32; modifiers: UInt32; init(keyCode:modifiers:) throws }
enum ShortcutError: Error { case missingModifier, unavailable(status: OSStatus) }
@MainActor final class GlobalShortcut {
  init(register: @escaping (Shortcut) throws -> EventHotKeyRef, unregister: @escaping (EventHotKeyRef) -> Void)
  func replace(with: Shortcut) throws
}
@MainActor final class Settings {
  init(defaults: UserDefaults, globalShortcut: GlobalShortcut, problems: ProblemReporter)
  var shortcut: Shortcut { get }
  func activateShortcut()               // startup; reports instead of throwing
  func changeShortcut(to: Shortcut) throws
  func setLaunchesAtLogin(_: Bool) throws
}
@MainActor final class MenuBarItem {
  init(presenter: LauncherPresenter, settings: Settings, catalog: CatalogMonitor, problems: ProblemReporter)
}
```

- [ ] **Step 1: Implement shortcut and settings.** Default Cmd+Shift+Space; Cmd, Control, or Option
  required; registered exclusively. Register the new one before unregistering the old, and store it
  only after success. Undecodable stored values alert and leave the stored value untouched while
  using the default. The settings window holds a recorder, "press it now to test", and launch at
  login (off by default).
- [ ] **Step 2: Implement the menu bar item.** Left click toggles. Right-click or Control-click opens a
  menu: current problems, Settings, Rescan, Quit. Use the technique the spike proved so a click
  while open does not dismiss and re-summon.
- [ ] **Step 3: Implement the Composition Root.** A second copy shows "TakeOff is already running" and
  quits. Order: reporter, history, catalog scan, shortcut, menu bar item. The catalog's `onSnapshot`
  calls `LaunchService.reconcile`. Alert messages name the problem and what to do.
- [ ] **Step 4: Write the build script** (`set -euo pipefail`): release build, assemble
  `build/TakeOff.app`, ad hoc sign.
- [ ] **Step 5: Write the tests.**

```swift
@Test func shortcutWithoutModifierIsRejected()
@Test func failedReplacementKeepsTheOldShortcut()   // old still registered and stored
@Test func newIsRegisteredBeforeOldIsRemoved()      // events == ["register", "unregister"]
@Test func undecodableStoredShortcutAlertsAndIsNotOverwritten()
```

- [ ] **Step 6: Verify.** `swift test` passes, `./Scripts/build-app.sh` exits 0,
  `codesign --verify build/TakeOff.app` prints nothing, and
  `grep -rE "import (AppKit|Carbon|SwiftUI)" Sources/TakeOffCore` finds nothing.

---

### Task 9: Manual acceptance

**Files:** Modify `docs/architecture/overview.md` (measured results and answered questions only).

- [ ] **Step 1: The user runs the 12 manual checks** in the overview's Testing seams section.
- [ ] **Step 2: The user measures** summon time and scrolling frames in Instruments, and hidden CPU
  and memory in Activity Monitor, against the Global Constraints. A miss is discussed before tuning.
- [ ] **Step 3: Record** the results and any answered open questions.
