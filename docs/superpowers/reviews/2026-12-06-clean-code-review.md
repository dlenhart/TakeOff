# TakeOff: Clean Code review (2026-12-06)

Scope: all 80 Swift files under `Sources/` (5,772 lines, 1,075 of them comments, about 19%). Baseline before any
change: `swift build` clean, 498 tests in 53 suites pass. Status: all five batches carried out on 2026-12-06 (see PROGRESS.md); a few items were skipped under the
"abstract at 3+ copies" rule, noted there.

Overall: the architecture holds up well. Ports and Adapters is clean (the core imports only Foundation), the
Composition Root is the only wiring point, the patterns in use (Mediator, Adapter, Template Method,
Producer-Consumer, MVP, Repository) are named and fit. Most constants are already named `private static let`. The
problems are local: comment volume, a handful of magic values, about a dozen duplications, eight long functions,
and three crowded files. I found no new correctness bugs; the known open items are listed at the end.

## 1. Comments

The main complaint is fair. Patterns that make them read as machine-written:

- Restating the name: `/// Creates a closed presenter.`, `/// The title bar text.`, `/// Forwards to CarouselMotion.step(_:)`.
- Long hedged paragraphs where one line would do: `IconCache` class doc (11 lines), `FolderApplicationCatalog`
  and `IconCache.load` repeat the same thread-pool paragraph, `LauncherCompanionCoordinator` properties.
- Anecdotes and dates: "seen in a log, 2026-12-06", "measured 2026-12-06", "final review, 2026-12-05".
- References to rulings that now live only in the git-ignored ledger: `(R42)` in `FocusHandback`, `(R45)` in
  `SecondCopyGuard`. ADR references are fine (`docs/` is committed).
- Values repeated in prose that drift from the constant: "over 150 ms" (two doc comments) next to
  `animationSeconds = 0.150`; "halves every 14 days" next to `halfLifeInDays`; "max 10" next to `ChosenTopApps.limit`.

Proposed rules: one-line `///` on every type and every non-private member (your rule: interfaces get doc comments),
saying only what the name does not; private members get a `//` only for a *why*; keep the genuine invariants (icon
eviction rules, focus timing, link handling in the folder scan) but in plain, short sentences; no dates, no
R/D numbers, no numbers that duplicate a constant. Expect roughly a 40-50% cut in comment lines.

## 2. Magic numbers and strings

Already good: `CarouselMotion.pointsPerItem`, `UsageRanking.halfLifeInDays`, `LaunchService.retainedDays`,
`SlotArrangement.loopingThreshold`, `ChosenTopApps.limit`, `LauncherLayout`, `IconCache` sizes, scroll timings,
`Settings` defaults keys. The Hinnant date constants (719_468, 146_097, 153...) are algorithm constants with a
citation; naming them would hurt readability, so leave them.

Unnamed values to fix:

| Where | Value |
|---|---|
| `LauncherContentView.addSearchPill` | pill corner radius 22, font size 15 (also in `placeholder`), field frame x 40 / width 220 / pill height 44 |
| `LauncherContentView.configureClearButton` | frame (268, 12, 20, 20) |
| `LauncherContentView` gear and info buttons | symbol point size 13 (twice) |
| `LauncherContentView.addVersionLabel` | font size 11 |
| `CarouselView` | hover plate colour `white 1, alpha 0.12`; key paths `"transform"`, `"opacity"` (3 uses) |
| `CarouselGeometry` | offset and size stop tables are named arrays: fine |
| `FolderChangeNotifier` | default latency `2` |
| `HistoryDateText.timestamp` | 3600, 60 (seconds per hour and minute) |
| `MenuBarIcon` | warning symbol size 9, gap 1 |
| `SmallIconView` | corner ratio 0.22 (and `CarouselGeometry.hoverPlateCornerRatio` is 0.18: two icon-corner ratios) |
| `AboutView`, `HelpView`, `SettingsView`, `AppPickerSheet` | widths 300 / 460 / 460 / 400x500, padding 24 / 12, icon 96, spacings |
| `ApplicationFolderScan` | `"app"`, `".app"`, `"CFBundleIdentifier"`, `"CFBundleExecutable"`, `"path:"`, `"/Contents/MacOS/"` |
| `IconDecoder` | `"/Contents/Info.plist"` |
| `VersionLabel`, `AboutText` | `"CFBundleShortVersionString"` (twice), `"TakeOff Launcher"` (twice), `"dev"` (twice) |
| `JsonLaunchHistoryRepository` | `"launch-history.unreadable-"` and `".json"` rebuild the file name by hand |
| `main.swift`, `HistoryProblemMessage` | `"~/Library/Application Support/TakeOff"` (twice, besides `CompositionRoot.dataFolder`) |
| `LauncherContentView`, `MenuBarIcon` | SF Symbol names `"xmark.circle.fill"`, `"gearshape"`, `"info.circle"`, `"exclamationmark.triangle.fill"` |
| `TopAppsSection` | "(max 10)", "up to ten" hard-code `ChosenTopApps.limit` |
| `ClosableWindow` | `"w"` |

User-facing sentences are inline in `CatalogMonitor`, `LauncherPresenter`, `LauncherPanel`, `OutsideClickMonitor`,
`MenuBarItem`, `CompositionRoot`, `Settings`, `SettingsWindowModel`, `SelectionLabel`, `main.swift`, while
`HelpText`, `AboutText`, `HistoryProblemMessage` and `ShortcutProblemMessage` already hold theirs. Inconsistent.

## 3. DRY

1. **`stat` + `errno` presence check** written twice (`ApplicationFolderScan.isPresent`, `IconDecoder.modificationDate`),
   and `POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)` five times (scan x2, icons, `InstanceLock` x2).
2. **Drawing a workspace icon into a bitmap**: `IconDecoder.decodeSystemIcon` and `SmallIconStore.drawIcon` are the
   same code at different sizes (the comment even says "same technique").
3. **Bundle version text**: `VersionLabel` and `AboutText` both read the version and both fall back to "dev".
4. **Data folder path**: `CompositionRoot.dataFolder` plus the same path spelled out in two messages.
5. **Pointer screen + centring**: `LauncherPanel.show` and `FocusReturningWindowController` both look up the
   pointer's screen and report "no display"; the panel centres by hand instead of `WindowPlacement` (and does not round).
6. **Bottom-row buttons**: gear and info configuration are line-for-line identical apart from symbol, tooltip,
   action and frame; the clear button shares most of it.
7. **Reading stored JSON from `UserDefaults`**: `Settings.loadStoredShortcut` / `loadStoredTopApps` repeat
   "Data or throw coderReadCorrupt, then decode".
8. **Shortcut text pair**: `HelpWindowModel` and `SettingsWindowModel` both compute symbols + spelled-out text.
9. **Colours**: `panelBackground` and `windowBackground` repeat the same RGB with different alpha.
10. **Presenter refresh**: `clearQuery`, `updateQuery`, `catalogDidChange`, `rankingDidChange` repeat
    "guard session; change it; onUpdate(content, false)".
11. **`LauncherSession`**: `init` and `updateQuery` both run makeLayout then makeMotion.
12. **`LauncherContentView.panelSize`** only aliases `LauncherLayout.panelSize`.

## 4. Long functions (Clean Code: small, one level of abstraction)

| Function | Lines | Split into |
|---|---|---|
| `ApplicationFolderScan.examineChild` | ~47 | read entry facts (link, hidden, resolved, dir, package) into a small struct; then `examineApplicationEntry` / `descendIfFolder` |
| `IconCache.prepare` | ~37 | `uniqueIdentities(of:)`, `forgetUnlisted(_:)`, `markInFlight(wanted:)`, `identitiesThatFit(_:)` |
| `JsonLaunchHistoryRepository.load` | ~35 | `refuseLink()`, `readFileData()`, `decodeVersion(from:)`, `decodeHistory(from:)` |
| `LauncherCompanionCoordinator.companionDidClose` | ~26 | `rememberPreviousApplication`, `handFocusBackThenRestoreLauncher` |
| `LauncherContentView.addSearchPill` | ~25 | `makePill()`, `configureSearchField()` |
| `IconCache.loadAndStore` | ~25 | `handleLoadFailure`, `handle(outcome)` |
| `MenuBarItem.buttonPressed` | ~22 | `currentPress()` returning the facts, then `perform(action)` |
| `LauncherPresenter.launch` | ~22 | message text moves out (see section 2), leaving a short catch ladder |

## 5. Structure and patterns

- **Crowded files**: `LauncherCompanionCoordinator.swift` holds two protocols, the `HeldLauncher` adapter, the
  coordinator, the static focus hand-back and `OneShotObservation`; `IconCache.swift` holds `IconStamp` and
  `IconDecoder`; `SmallIconStore.swift` holds `SmallIconView`. Split one type per file.
- **Tuples as return types**: `CarouselGeometry.place` and `hoverPlate`, `IconLoadQueue.removeNext`,
  `HelpText.labelAndText`. Small named structs read better (Clean Code: fewer anonymous structures).
- **Naming against your is/has rule**: `shouldIgnoreShortcut`, `handsFocusBackOnClose`, `launchesAtLogin`
  (property in `Settings` and `SettingsWindowModel`). Suggested: `isShortcutIgnored`, `isHandingFocusBackOnClose`,
  `isLaunchingAtLogin`.
- **Template Method via `fatalError`** in `FocusReturningWindowController`: works and is named; a protocol would be
  more idiomatic Swift but would cost more than it buys. Leave.
- **`TakeOffColors` is `@MainActor`** only because of SwiftUI; fine.

## 6. Correctness: open items (no new bugs found)

- `LauncherPanel` centres without rounding (half-point origin possible). Folded into DRY item 5.
- `FocusHandback`: a refused activation is not reported (existing TODO).
- `FocusReturningWindowController`: Settings and About each remember their own previous app (existing TODO).
- Known from earlier: Return in the picker's Filter closes the sheet; picker and icon row do not refresh if a scan
  finishes while Settings is open; Settings open on another display stays there when floated.

## 7. Safety net

Every change above is meant to keep behaviour identical. Before each batch: `swift build` and `swift test` (498 in
53 suites); after each batch the same, plus `./Scripts/build-app.sh`. Tests change only where they name a moved or
renamed constant or type. A short hand-check list follows the last batch.
