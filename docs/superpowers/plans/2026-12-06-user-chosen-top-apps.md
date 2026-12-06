# User-Chosen Top Apps Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let users pick up to ten apps in Settings that always come first in the launcher.

**Architecture:** The core gains an explicit "prioritized" tier in `NameMatcher` ordering and a pure resolver that maps stored picks onto the scanned apps. `Settings` stores the toggle and picks; the presenter asks for the prioritized set when it builds a session and re-ranks an open launcher when picks change. The UI is a new Settings section plus a SwiftUI sheet on the Settings window — no new window.

**Tech Stack:** Swift 6, AppKit, SwiftUI (Observation), Swift Testing, SwiftPM. `swift build`, `swift test`, `./Scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-06-user-chosen-top-apps-design.md`

## Global Constraints

- No git: never run `git commit`; the user commits. Snapshot-and-diff review.
- `TakeOffCore` stays free of AppKit. `SlotArrangement` and `CarouselGeometry` do not change.
- Limit: ten picks (`ChosenTopApps.limit = 10`).
- Copy, verbatim: section header "Top apps"; toggle "User sets top used apps (max 10)"; row label "Choose up to ten apps"; button "Select apps…"; empty picks "No apps chosen yet."; count "N of 10" (e.g. "6 of 10"); sheet search placeholder "Filter"; sheet button "Done"; catalog loading "TakeOff is still scanning your apps."; catalog failed "TakeOff could not read your apps. Try Rescan Applications in the menu."
- Toggle off: ordering exactly as today; picks stay stored.
- The list is a sheet on the Settings window; the launcher-behind-Settings code (`LauncherSettingsCoordinator`) is not modified.
- The list must not use `IconCache` (byte limit, single `onIconReady` consumer); use `NSWorkspace.shared.icon(forFile:)`.
- User code rules: long intention-revealing names, is/has booleans, comments explain why, doc comments on internal APIs, fail fast. Tests after implementation. No UI automation or screenshots.

## Review Focus

1. **A picked app that is uninstalled** — must not count toward ten, not appear, and free its slot. Pinned: Task 1 `resolveDropsPicksThatAreNotInstalled`, Task 3 `uninstalledPicksDoNotCountTowardTheLimit`.
2. **A picked app moved to another folder** (same bundle id, new path) — stays picked. Pinned: Task 1 `resolveFollowsAMovedAppByBundleIdentifier`, `resolveIgnoresAnAmbiguousBundleIdentifier`.
3. **Typing in the launcher with picks** — a later-word match that is picked must not beat a name-start match. Pinned: Task 1 `matchQualityStillComesBeforePriority`.
4. **Changing picks while the launcher is open with typed text** — re-ranks, keeps the text. Pinned: Task 2 `rankingChangeReordersTheOpenLauncherAndKeepsTypedText`.
5. **Stored picks unreadable** (corrupt defaults) — no crash; treated as no picks, reported as a non-alert problem, stored value left alone. Pinned: Task 2 `unreadableStoredPicksAreReportedAndIgnored`.

---

### Task 1: Core — prioritized tier and pick resolver

**Files:**
- Modify: `Sources/TakeOffCore/NameMatcher.swift`, `Sources/TakeOffCore/LauncherSession.swift`
- Create: `Sources/TakeOffCore/ChosenTopApps.swift`
- Test: `Tests/TakeOffCoreTests/NameMatcherTests.swift`, `Tests/TakeOffCoreTests/LauncherSessionTests.swift`, new `Tests/TakeOffCoreTests/ChosenTopAppsTests.swift`

**Interfaces (Produces):**
- `NameMatcher.matches(query: String, in: [InstalledApplication], scores: [ApplicationIdentity: Double], prioritized: Set<ApplicationIdentity> = []) -> [InstalledApplication]` — order: match quality, then prioritized before not, then the existing keys (score, folded name, name, path). Doc comment updated.
- `LauncherSession.init(applications:scores:prioritized: Set<ApplicationIdentity> = [])`; the set is kept and used by `updateQuery` too.
- `public enum ChosenTopApps { public static let limit = 10; public static func resolve(_ stored: [ApplicationIdentity], in applications: [InstalledApplication]) -> [ApplicationIdentity] }` — for each stored identity in order: an installed app with the same identity; else the single installed app with the same bundle identifier (none or several → dropped); duplicates removed; at most `limit` results.

- [ ] **Step 1: Implement** the three items above.
- [ ] **Step 2: Tests**
  - `NameMatcherTests.prioritizedAppsComeFirstWithAnEmptyQuery`: apps A (score 5), B (score 1), C (score 0); prioritized {C} → order C, A, B.
  - `NameMatcherTests.prioritizedAppsAreOrderedByScoreAmongThemselves`: prioritized {B, C} → B, C, A.
  - `NameMatcherTests.matchQualityStillComesBeforePriority`: "Calendar" (name start for "ca", unpicked) and "Big Calculator" (later word, picked) → Calendar first.
  - `NameMatcherTests.withinOneMatchQualityPicksComeFirst`: "Calculator" picked score 0, "Calendar" unpicked score 9, query "ca" → Calculator first.
  - `LauncherSessionTests.prioritizedSurvivesAQueryChange`: session with prioritized {C}; `updateQuery("")` after `updateQuery("x")` → layout rank 1 is C.
  - `ChosenTopAppsTests`: `resolveKeepsStoredOrderOfInstalledPicks`, `resolveDropsPicksThatAreNotInstalled`, `resolveFollowsAMovedAppByBundleIdentifier`, `resolveIgnoresAnAmbiguousBundleIdentifier` (two installed copies share the id, stored path matches neither → dropped), `resolveRemovesDuplicates` (stored path entry and a moved entry resolving to the same app → once), `resolveKeepsAtMostTen` (12 stored, all installed → first 10).
- [ ] **Step 3: Run** `swift test` (all pass) and `swift build` (no warnings).
- [ ] **Step 4: Leave uncommitted.**

---

### Task 2: Storage, ranking wiring, live re-rank

**Files:**
- Modify: `Sources/TakeOff/System/Settings.swift`, `Sources/TakeOff/System/ProblemReporter.swift` (new `Problem.topApps`), `Sources/TakeOff/Launcher/LauncherPresenter.swift`, `Sources/TakeOff/CompositionRoot.swift`
- Test: `Tests/TakeOffTests/SettingsTests.swift`, `Tests/TakeOffTests/LauncherPresenterTests.swift`, `Tests/TakeOffTests/CompositionRootTests.swift` (if a wiring test is cheap)

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `Settings`: `static let isUsingChosenTopAppsDefaultsKey = "usesChosenTopApps"`, `static let chosenTopAppsDefaultsKey = "chosenTopApps"` (JSON array of `ApplicationIdentity`); `private(set) var isUsingChosenTopApps: Bool` (default false); `private(set) var chosenTopApps: [ApplicationIdentity]` (as stored, default []); `func setUsingChosenTopApps(_ isEnabled: Bool)`; `func setChosenTopApps(_ identities: [ApplicationIdentity])` — `precondition(identities.count <= ChosenTopApps.limit)`; both persist then call `onTopAppsChange?()`; `var onTopAppsChange: (() -> Void)?`; `func prioritizedIdentities(in applications: [InstalledApplication]) -> Set<ApplicationIdentity>` = `isUsingChosenTopApps ? Set(ChosenTopApps.resolve(chosenTopApps, in: applications)) : []`.
  - Unreadable stored picks (not `Data`, or not decodable): `chosenTopApps = []`, stored value left alone, `problems.report(.topApps, message: "TakeOff could not read your chosen top apps, so it orders apps by use. Choose them again in Settings.", isAlert: false)`. (`isUsingChosenTopApps` is a plain Bool; a non-Bool reads as false.)
  - `LauncherPresenter`: `var prioritizedIdentities: ([InstalledApplication]) -> Set<ApplicationIdentity> = { _ in [] }`, used in `makeSession()`; `func rankingDidChange()` — when open and a list exists: rebuild the session keeping `typedText`, then `onUpdate?(content, false)`; when open without a list it does nothing (`catalogDidChange` covers that); closed → nothing.
  - `CompositionRoot`: in `connectPanel()` (or `start()`), `presenter.prioritizedIdentities = { [weak self] in self?.settings.prioritizedIdentities(in: $0) ?? [] }` and `settings.onTopAppsChange = { [weak self] in self?.presenter.rankingDidChange() }`; `catalogDidLoad` passes `prioritized: settings.prioritizedIdentities(in: snapshot.applications)` to `NameMatcher.matches` for `icons.prepare`. Keep `Settings` creation after history and scan as today (it is lazy; the closures read it only when called, after `start()` has made it).

- [ ] **Step 1: Implement** the above.
- [ ] **Step 2: Tests**
  - `SettingsTests.chosenTopAppsAreOffAndEmptyByDefault`.
  - `SettingsTests.chosenTopAppsSurviveARestart`: set toggle on and two identities; a new `Settings` over the same defaults reads them back in order.
  - `SettingsTests.changingTopAppsTellsTheListener`: each setter calls `onTopAppsChange` once.
  - `SettingsTests.prioritizedIdentitiesAreEmptyWhileTheToggleIsOff`: picks stored, toggle off → []; toggle on → the resolved set.
  - `SettingsTests.unreadableStoredPicksAreReportedAndIgnored`: store `"garbage"` under the key → `chosenTopApps == []`, a `.topApps` non-alert message, stored value unchanged.
  - `LauncherPresenterTests.summonPutsPrioritizedAppsFirst`: presenter with `prioritizedIdentities` returning {lowest-score app} → shown session's rank 1 is that app.
  - `LauncherPresenterTests.rankingChangeReordersTheOpenLauncherAndKeepsTypedText`: open, `updateQuery("a")`, change the closure, `rankingDidChange()` → one `onUpdate`, new order, session query still "a".
  - `LauncherPresenterTests.rankingChangeWhileClosedDoesNothing`.
- [ ] **Step 3: Run** `swift test`, `swift build` (no warnings).
- [ ] **Step 4: Leave uncommitted.**

---

### Task 3: Settings section and app-picker sheet

**Files:**
- Modify: `Sources/TakeOff/System/SettingsWindowModel.swift`, `Sources/TakeOff/System/SettingsView.swift`, `Sources/TakeOff/System/SettingsWindow.swift` (init takes the catalog), `Sources/TakeOff/CompositionRoot.swift` (pass `catalog`)
- Create: `Sources/TakeOff/System/TopAppsSection.swift` (the section), `Sources/TakeOff/System/AppPickerSheet.swift` (the sheet)
- Test: `Tests/TakeOffTests/SettingsTests.swift` (`SettingsWindowModelTests`)

**Interfaces:**
- Consumes: Task 1 (`ChosenTopApps`, `NameMatcher`), Task 2 (`Settings` members).
- Produces:
  - `SettingsWindowModel.init(settings:catalogState: @escaping () -> CatalogMonitor.State, isRunningFromAppBundle:)`; `SettingsWindow.init(settings:catalog:problems:)` passes `{ catalog.state }`.
  - Model state: `private(set) var isUsingChosenTopApps: Bool`; `private(set) var chosenApplications: [InstalledApplication]` (resolved picks in stored order, for the icon row); `var chosenCountText: String` ("N of 10"); `var isShowingAppPicker = false`; `var appPickerQuery = ""`; `var appPickerRows: [AppPickerRow]`; `var catalogStatusText: String?` (loading / failed copy, nil when ready).
  - `struct AppPickerRow: Identifiable, Equatable { let application: InstalledApplication; let isChosen: Bool; let isSelectable: Bool; var id: ApplicationIdentity }` — rows = `NameMatcher.matches(query: appPickerQuery, in: snapshot.applications, scores: [:])` (name order when the query is empty); `isSelectable = isChosen || resolvedCount < ChosenTopApps.limit`.
  - Commands: `setUsingChosenTopApps(_:)`, `toggleChoice(of identity: ApplicationIdentity)` — adding appends, removing removes; saves the **resolved** list (uninstalled picks drop out at this save); adding at the limit is a precondition failure (the UI disables it). `refresh()` also reloads the top-apps state; the sheet re-reads rows from `catalogState()` when shown.
  - Views: `TopAppsSection` inside the Form after "Shortcut": toggle row; when on, a row "Choose up to ten apps" + "Select apps…" button (same button style as the shortcut button) that sets `isShowingAppPicker`, and a row with up to ten 24 pt icons (`NSWorkspace.shared.icon(forFile: path)`) plus `chosenCountText`, or "No apps chosen yet.". Rows use the existing `raisedRowBackground()` (move it to a shared internal extension if needed). `AppPickerSheet` presented with `.sheet(isPresented:)` from `SettingsView`: about 400 × 500, dark styling like Settings (`TakeOffColors`), search field (placeholder "Filter") bound to `appPickerQuery`, a `List` of rows (checkbox `Toggle` with `.toggleStyle(.checkbox)`, 20 pt icon, name; disabled when not selectable), footer with `chosenCountText` and "Done" (default action, closes). When `catalogStatusText` is non-nil it shows that text instead of the list.

- [ ] **Step 1: Implement** the above.
- [ ] **Step 2: Tests** (`SettingsWindowModelTests`, with a fake catalog state closure returning `.ready(snapshot)`):
  - `pickerListsEveryAppByNameWithNoneChosen`.
  - `pickerFilterUsesLauncherMatching`: query "cal" keeps "Calendar" and "Big Calculator", drops "Notes".
  - `togglingAChoiceSavesItAndUpdatesTheCount`: toggle two → settings has both in order, `chosenCountText == "2 of 10"`, rows show them chosen; toggle one off → "1 of 10".
  - `atTheLimitUnchosenRowsAreNotSelectable`: choose ten → unchosen rows `isSelectable == false`, chosen rows true.
  - `uninstalledPicksDoNotCountTowardTheLimit`: settings store ten picks, one not installed → count "9 of 10", unchosen rows selectable; toggling another saves a list without the uninstalled pick.
  - `catalogStatusTextFollowsTheScan`: `.loading` → loading copy, `.failed` → failed copy, `.ready` → nil.
  - `turningTheToggleOnAndOffKeepsThePicks`.
- [ ] **Step 3: Run** `swift test`, `swift build` (no warnings), `./Scripts/build-app.sh`.
- [ ] **Step 4: Leave uncommitted.**

## Hand checks (user, on build/TakeOff.app)

1. Settings shows "Top apps" with the toggle off; ordering unchanged.
2. Toggle on: "Select apps…" and "No apps chosen yet." appear.
3. Select apps: sheet over Settings, search filters, icons and names show, ticking updates the count; at ten, others grey out; Done closes.
4. With the launcher open behind Settings (gear), ticking an app moves it to the centre right away.
5. Close Settings, reopen the launcher: picks are first (rank 1 centre, 2 right, 3 left), others follow by use.
6. Type in the launcher: name-start matches still lead; picks lead among them.
7. Toggle off: order back to by-use; toggle on: picks return.
8. Quit and reopen TakeOff: toggle and picks remembered.
