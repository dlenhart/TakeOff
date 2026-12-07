# TakeOff: where we stopped (2026-12-07)

**FIRST ON RESUME (order agreed with the user):**
**NEXT SESSION STARTS HERE (user, 2026-12-07): begin planning the rename to "Launchwheel" (one capital). Bundle ID
agreed: `com.drewlenhart.launchwheel` (user: "that's a good bundle id, I'm fine with that"). Customers are pointed
to drewlenhart.com/apps; no custom domain. The repo stays PRIVATE (user: always private for now), so the GitHub
name/licence questions are not urgent. Plan the rename first (discuss before coding): names in AppConstants/UserText/
Info.plist, bundle ID, migration of UserDefaults (shortcut, top apps) and Application Support/TakeOff (history,
lock), launch-at-login re-registration, README/CLAUDE.md/help text/overview, icon text if any, tests that pin names
(ConstantsTests, SecondCopyGuardTests), ADR replacing 0003. Then Task 9 leftovers (A7, A9, A13+A14, A15) on the
renamed build.**
**NEW 2026-12-07: the user will PUBLISH the app (getting an Apple Developer licence). A Windows launcher is already
named "Takeoff" (github.com/akiraeng/takeoff-launcher, MIT, ~46 stars, likely older), so RENAME before 1.0 and before
signing. Open decisions (asked of the user): new name; reverse-DNS bundle ID (replaces `local.takeoff.launcher`,
set in Resources/Info.plist, pinned in SecondCopyGuardTests); distribution channel (Developer ID + notarization
outside the App Store vs Mac App Store, which needs the sandbox; ADR 0003 says unsandboxed); licence (no LICENSE
file yet). Rename must migrate or knowingly drop: UserDefaults domain (shortcut, top apps), Application Support
folder (history; name pinned in ConstantsTests), launch-at-login registration. Then re-run the remaining Task 9
checks on the renamed, signed build.**
**Name/bundle ID status (2026-12-07): ON HOLD. The user will pick the bundle ID when the Apple Developer licence
arrives. The bundle ID need not contain the app name (e.g. a neutral `com.<their domain>.<something>`), so the name can
be decided later. Name still open: keeping "TakeOff" (pair it with "for Mac") is a legitimate option; candidates
discussed: Clearance, Wheels Up, FlightDeck, LaunchDeck, TakeOff + a word; Offwall checked (no clash found, but looks
like "offerwall" and reads as "off the wall"). Checked and rejected: LaunchLoop (a Windows launcher), Quickspin (casino
studio), Flashpad (notes apps), LaunchDeck (a Mac launcher), Take-Off Launcher (same clash). ScrollLaunch: only an old
Android "Scroll Launcher". FAVOURITE so far: **Launchwheel** (no app found by that name; nearest: Android "Wheel
Launcher", radial launchers like Kando). User: no custom domain; customers go to drewlenhart.com/apps (so a natural bundle ID would be
`com.drewlenhart.<app>`; still the user's pick when the licence arrives). Tagline idea: "Mac App Launcher" (Claude
suggested "A carousel app launcher for Mac" to explain "wheel"). Still to check: USPTO. User browsed the Mac App Store
(2026-12-07): no scrollable/carousel app launcher found, and no "Launchwheel".**
**LATEST 2026-12-07: final code review + security review DONE. Fix batch (review items 1, 2, 3, 5, 6 and S2
`O_NOFOLLOW`) applied, 528 tests pass, committed by the user (a5ec660). User retested checks 3 and 4: PASS
("everything works as expected"). A8 PASSED (user). NEXT: the paused Task 9 steps (A7, A9, A13+A14, A15; A6 skipped by the user), Task 9 part D
(overview.md) DONE; then the user signs the app (hardened runtime) themselves.
Later: Hidden apps picker; the 2-leak / 112-byte investigation (needs MallocStackLogging=1).**
**STATUS 2026-12-07: items 1 and 2 (a-e) are IMPLEMENTED, 522 tests pass (9 new), build clean, build/TakeOff.app
rebuilt (not launched). Awaiting the user's hand checks (listed in the session reply; repeat them from the items
below if lost). Uncommitted. Deviation from plan: `SmallIconStore` did not need moving; it lives in
`SettingsWindowModel`, which the `SettingsWindow` controller owns for the whole run, so it survives the released
window. New files: `Applications/HiddenApplicationRule.swift`, `System/MemoryPressureMonitor.swift`,
`Tests/TakeOffTests/HiddenApplicationRuleTests.swift`. About now opens from the menu through the coordinator too
(floats above a held launcher). Memory re-measured: 50 MB (was 78), flat for 30 min idle, CPU 0%; `leaks` reports 2 leaks / 112 bytes, constant
(was 0 before; source unknown). User hand checks 2-6 PASSED (2026-12-07); check 1 (focus fix from the menu) PASSED too
(user: "seems to be working"); Task 9 A1 PASSED (user, 2026-12-07). The faded launcher in the check-6 screenshot was the README screenshot on the GitHub page behind it,
not a bug. Task 9 PAUSED by the user ("hold onto these last test steps"); left: A6 (optional), A7, A8, A9, A13+A14,
A15 (A2's "another Space" not tried; counted done). Results so far are in the checklist.**
1. Apply the menu-window focus fix (section below). User: finish the memory check first (done), then the fix.
2. The user's improvements list (2026-12-07), "just implement" once agreed; all decisions below are made:
   a. Launcher's bottom-right version label: "TakeOff Launcher v1.0.0" -> "TakeOff v1.0.0". Change only
      `UserText.Launcher.versionLabel` (use `AppConstants.productName`, not `productLine`); the About window keeps
      "TakeOff Launcher" (`UserText.About.productLine`). Update the two expectations in `LauncherPanelPartsTests`
      (lines ~203, ~208) and `ConstantsTests.versionLabelFallsBackToDev` if it pins the text; doc comment too.
   b. How to Use window: an "About TakeOff" button left of OK. It closes How to Use and opens About. Only the Help
      window gets this button (user: "only in this sequence"); OK stays the default button on the right. DECIDED by
      the user ("definitely A"): when How to Use was opened from the launcher's ⓘ, the launcher stays held: About
      becomes a `LauncherCompanionWindow` and joins `LauncherCompanionCoordinator`, floats above the launcher, and
      closing it gives the launcher typing back. Open About as a companion BEFORE closing Help, so the hold never
      drops to zero in between. From the menu bar path, behaviour is as today. The About window keeps the heading
      "TakeOff Launcher" (only the launcher label changes in 2a). Update README (How to Use window), CLAUDE.md
      (About is now a companion), HelpText if it mentions About.
   c. Memory: release each companion window when it closes (Settings, How to Use, About) and build it fresh on the next open.
      Keep `SmallIconStore` alive for the whole run (move it out of `SettingsWindowModel`, e.g. owned by the
      Composition Root and injected) so picker icons are never redrawn (~1 MB, ~135 x 6 KB). Check that per-open state
      (centring, floating state, `isHandingFocusBackOnClose`, `onClose`, coordinator membership) still works with a
      fresh window each time. User cares most that Settings stays quick; About/Help redraw time doesn't matter.
   d. Memory: empty `IconCache` on memory pressure (`DispatchSource.makeMemoryPressureSource(eventMask: [.warning,
      .critical])`); icons are prepared again in ranked order on the next summon. User: "we can add #2".
   Expected from c + d: dormant ~45-50 MB after windows close (estimate; measure after: open/close each window, read
   `footprint <pid>`; never launch or quit the app yourself). Not chosen: freeing the launcher's own layers on hide.
   e. Hide uninstallers and helper apps (user, 2026-12-07; answers open question 4). DECIDED: options 1 and 2 now:
      (1) hide apps whose name contains "uninstall" (case-insensitive); (2) hide apps whose Info.plist has
      `LSBackgroundOnly` = true, anywhere. Hidden means completely hidden, search included (Claude's default; the user
      did not object; confirm at implementation). Option 3 (LSUIElement in subfolders) rejected: guesses wrong. Update
      README "Which apps are listed" and the help text if it describes what is listed; overview open question 4.
      Background:
      Facts: the scan never enters .app bundles (`ApplicationFolderScan`, `!facts.isPackage`), so apps inside other
      apps are already not listed; the "helpers" seen are apps in vendor subfolders (maximumDepth 3). On this Mac:
      Topaz `uninstall.app`, Adobe `Creative Cloud Uninstaller`, `Creative Cloud Installer`, `Adobe Creative Cloud
      Diagnostics`, `AdobeCleanUpUtility`, `AdobeGCClient` (LSBackgroundOnly), `Creative Cloud Helper`
      (LSBackgroundOnly), `CCXProcess` (LSUIElement + LSBackgroundOnly), `Core Sync` (LSUIElement), `Creative Cloud`
      and `Creative Cloud Desktop App` (LSUIElement). Real apps in subfolders that must stay: Utilities apps,
      `Python 3.10/IDLE`, `Python Launcher`, `Topaz Sharpen AI`, `MAMP`. Options offered: name contains "uninstall"
      (case-insensitive); hide `LSBackgroundOnly` apps anywhere; hide `LSUIElement` apps only when in a subfolder;
      a manual "Hidden apps" picker in Settings reusing the top-apps picker.
3. Rest of Task 9, run once on the finished build AFTER all improvements (user, 2026-12-07): A1-A15 in the checklist `docs/superpowers/plans/2026-12-07-task-9-acceptance.md` (B3 timing dropped by the
   user; B1 result recorded; re-measure memory after 2c/2d). Then the final whole-project review.

**Final review + security review (2026-12-07): DONE, fixes applied, 528 tests pass, app rebuilt (not launched).**
Code review (skill, high, Sources/) found 6: FIXED (1) after `releaseIcons` look-ahead never resumed ->
`IconCache.prepareAgainIfReleased()` on each summon; (2) `replace` closed Help even if About failed to appear ->
Help stays, About leaves the hold; (3) `replace` overwrote the handback app of an About already held for the launcher;
(5) broken hidden apps were still reported as malformed -> hide check now runs before validity; (6) doc comment
reworded. LEFT by agreement: (4) "uninstall" substring also hides apps like "App Cleaner & Uninstaller" (user's chosen
rule; revisit with the Hidden apps picker, which could offer "show anyway"). Also LEFT, known issue: the deactivation
wait in `FocusHandback.handFocusBackAndAwaitDeactivation` has no timeout (never observed; fixing it would mean
retesting focus). User retest for this batch: start the new build, repeat checks 3 and 4 (About button from the
launcher and from the menu). Then remaining Task 9 steps (A6-A9, A13-A15), then the user signs the app.
Earlier note: Security
review done: no serious issues. User decisions: (S1) hardened runtime / proper signing: the user handles signing
LAST, themselves; (S2) add `O_NOFOLLOW` to the lock file `open` in `InstanceLock.acquire`: DO IT, batched with the
code-review fixes (DONE: `O_NOFOLLOW` added; a link there now fails fast with the "could not start" alert, test
added). Still-open older minor: the deactivation wait in `FocusHandback.handFocusBackAndAwaitDeactivation`
has no timeout.

**Later improvement (user wants it, not scheduled; come back after Task 9 / the final review):** a "Hidden apps" picker
in Settings (2e option 4): the user ticks any app to hide it from TakeOff, reusing the top-apps picker sheet (Filter,
checkboxes, `SmallIconStore` icons). Catches what 2e's rules miss (e.g. Creative Cloud Installer, Adobe Creative Cloud
Diagnostics, AdobeCleanUpUtility) and future clutter. Store the hidden identities in `UserDefaults` like the chosen top
apps; decide what happens if a hidden app is also a ticked top app.

**Dormant memory check (why 2c and 2d exist):** DONE (2026-12-07, fresh build, 07:20-08:20, user mostly idle). CPU 0.0% in every idle
sample; `leaks` 0 in all 6 checks; idle memory perfectly flat between uses (73 MB 07:31-07:47, 76 MB 07:49-08:11,
78 MB from 08:12). BUT the footprint steps up with use and never comes down: 18 (launch) -> 41 (first launcher open,
icon cache) -> 62 (Settings opened) -> 73 -> 76 (How to Use) -> 78 MB, over the 60 MB target. Growth vs the earlier
52 MB reading: CoreAnimation 8 -> 20 MB, untagged VM 11 -> 22 MB; malloc (icon cache, capped 24 MB) unchanged.
Diagnosis (likely, not proven): companion windows (Settings, How to Use, About, picker sheet) are built on first
open and kept hidden after close (`FocusReturningWindowController`: lazy `window`, `isReleasedWhenClosed = false`),
holding their layer backing stores and image buffers.

**Never launch, quit or relaunch TakeOff yourself** (user, 2026-12-07, angrily): the user starts and stops it.
Measure and read logs only.

**Menu-window focus bug: REOPENED and ROOT-CAUSED (2026-12-07 07:25, user reproduced it with Finder in front,
Settings opened behind Finder's window).** Evidence from the system log (no app logging needed; WindowServer's own
records, `/usr/bin/log show --predicate 'process == "WindowServer" AND subsystem == "com.apple.SkyLight.processes"'`;
note that `log` in zsh is a builtin, use `/usr/bin/log`):
- Working open (07:05:37, About, Brave in front): menu releases key focus at .647 (`ReleaseKeyFocusWithID`), then at
  .745 `SetFrontProcessWithInfo` makes TakeOff frontmost.
- Failed open (07:25:34, Settings, Finder in front): menu releases at .270, TakeOff's `sendAction:` (the menu item,
  so `show()` -> `NSApplication.shared.activate()`) at .277, and **no `SetFrontProcessWithInfo` ever follows**; Finder
  stays frontmost. macOS refused the cooperative activation request (macOS 14+ `activate()` may be declined); the
  window was ordered front only within the inactive app, hence behind Finder. Why macOS refused is unknown.
- Earlier logging run (07:05): even when it worked, `NSApp.isActive` was still false 300 ms after `activate()`.

**Agreed fix, NOT YET APPLIED** (in `FocusReturningWindowController.show()`, `Sources/TakeOff/System/`):
1. After `window.makeKeyAndOrderFront(nil)`, call `window.orderFrontRegardless()` so the window is always visible
   even when activation is refused (it then needs one click to take typing). This is the certain part.
2. Also ask for activation again after the menu has fully closed: `DeferredWork.performLater { NSApplication.shared
   .activate(); window.makeKeyAndOrderFront(nil) }` (the failed action ran 7 ms after the menu released). Unproven;
   cheap.
Then: comment explaining why (activation can be refused from a menu bar menu action), `swift build`, `swift test`,
`./Scripts/build-app.sh` (do NOT launch it), update README/HelpText only if user-visible (it is not), CLAUDE.md
"Focus and windows" gets a rule: windows shown from the menu bar menu must not rely on `activate()` succeeding.
Hand check for the user: with Finder or Brave in front, open About / Settings / How to Use from the menu bar menu
~10 times each; the window must always be visible in front; note whether it takes typing without a click.

# TakeOff: where we stopped (2026-12-06, end of session)

**FIRST ON RESUME:** pick up the menu-window focus bug below (user: "pick this up tomorrow"). Then the roadmap:
Task 9 (manual acceptance), then the final whole-project review.

**Clean Code pass: COMPLETE, hand-tested by the user ("everything seems to work").** All five batches done (details
in the section below and `docs/superpowers/reviews/2026-12-06-clean-code-review.md`). 513 tests pass, build clean,
build/TakeOff.app rebuilt. Folder is a git repo now; the user commits (baseline commit `2f8fb2f`); everything from the
pass is uncommitted (102 files; the Layout.swift rename is staged by `git mv`, nothing else is staged).

**Open bug (pre-existing, user saw it before the refactor; NOT a regression, confirmed by diffing the show path):**
choosing About / Settings / How to Use from the menu bar menu while another app (Brave) is frontmost SOMETIMES opens
the window behind everything, so it looks like nothing opened. Launcher gear/ⓘ paths are fine.
- Path: `MenuBarItem.showMenu` -> menu item action (`openAbout` / `openSettings` / `openHelp`) ->
  `FocusReturningWindowController.show()` -> `NSApplication.shared.activate()` then `window.makeKeyAndOrderFront`.
- Hypothesis (unproven): on macOS 14+ `activate()` is a cooperative request; from a status-item menu action, TakeOff is
  not active and the action runs while the menu is still dismissing, so macOS sometimes refuses -> window ordered front
  only within an inactive app -> behind Brave. Sporadic = timing.
- Next step agreed in principle, NOT started (user said "not yet"): temporary logging in `show()` (frontmost app,
  `NSApp.isActive` right after `activate()` and ~300 ms later, whether `didBecomeActiveNotification` fires); user
  reproduces with Brave in front while running `log stream --predicate 'process == "TakeOff"' --style compact`.
- Candidate fixes, pick from the evidence: (1) show the window after the menu has fully closed
  (`DeferredWork.performLater`), (2) add `orderFrontRegardless()` so it is never hidden even if activation is refused.
  Likely both. Remove the logging afterwards. Ask the user before coding (their rule: confirm the plan first).

# TakeOff: where we stopped (2026-12-06, Clean Code pass in progress)

**FIRST ON RESUME:** working through the Clean Code review `docs/superpowers/reviews/2026-12-06-clean-code-review.md`
in five batches, the user reviewing after each: (1) comments, (2) constants + messages, (3) DRY, (4) long functions,
(5) files, structs, is/has renames. User decisions: `Sources/TakeOff/Constants/` folder (AppConstants, Layout,
Timing), one `UserText` file for every user-facing sentence (HelpText, AboutText, HistoryProblemMessage,
ShortcutProblemMessage fold in), full scope, behaviour must stay identical (no regressions). Gate per batch: comment-
stripped code diff where relevant, `swift build`, `swift test` (baseline 498 tests in 53 suites), app rebuild.
- Batch 1 (comments) DONE and approved by the user.
- Batch 2 (constants + UserText) DONE, awaiting review: `Sources/TakeOff/Constants/`; HelpText, AboutText,
  HistoryProblemMessage, ShortcutProblemMessage, VersionLabel folded into UserText (files removed; recoverable from
  git); LauncherLayout moved to Constants/Layout.swift. All user strings verified identical. 508 tests (10 new in
  ConstantsTests.swift and LauncherLayoutTests). App rebuilt. Approved.
- Batch 3 (DRY) DONE, awaiting review: FileStatus + POSIXError.fromCode, WorkspaceIconRenderer, WindowPlacement
  .pointerScreenFrame (launcher now rounds its origin), button factory, presenter refresh helpers. Skipped by the
  user's 3+ rule: UserDefaults decode, shortcut text pair, LauncherSession rebuild. 513 tests. App rebuilt. Approved.
- Batch 4 (long functions) DONE, awaiting review: the 8 listed plus run/makeSnapshot (scan), setAsideInvalidFile,
  SettingsView, HelpView and AppPickerSheet views. Only ApplicationFolderScan.readFacts is still >20 lines (22, one do/catch).
  513 tests. App rebuilt. Approved.
- Batch 5 (files, structs, renames) DONE, awaiting review: coordinator file split into HoldableLauncher,
  HeldLauncher, LauncherCompanionWindow; handFocusBackAndAwaitDeactivation moved to FocusHandback; IconDecoder.swift,
  SmallIconView.swift; CarouselPlacement, HoverPlate, QueuedIcon, LabeledLine replace tuples; renames
  isShortcutIgnored, isHandingFocusBackOnClose, isLaunchingAtLogin/setLaunchingAtLogin. 513 tests. App rebuilt.
  Clean Code pass complete once approved; then roadmap: Task 9, final review.

# TakeOff: where we stopped (2026-12-06, docs written)

**Git (2026-12-06):** the folder is now a git repo (moved in from the empty sibling `TakeOff` repo, one "Initial commit", no remote yet). `.gitignore` ignores `.build/`, `build/`, `.swiftpm/`, `.DS_Store` and `.superpowers/` (user: do not commit it). The user commits. Older notes below that say "No git" are out of date.

**FIRST ON RESUME:** roadmap step 1 is DONE pending the user's read-through: `CLAUDE.md` and `README.md` written at
the project root (CLAUDE.md requires updating both with every feature). Next: Task 9 (manual acceptance), then the
final whole-project review (both described in the section below). Noted for Task 9's overview update: the overview
still mentions the Settings "press it now to test" line, which was removed in round 1 (D14-D20 era).

# TakeOff: where we stopped (2026-12-06, end of session — context cleared by the user)

**FIRST ON RESUME:** all improvements are built and accepted by the user. Continue the roadmap, in this order
(recommended, user to confirm):
1. `CLAUDE.md` and `README.md` at the project root (details in the "Documentation" section further down; README can
   reuse the help window's text in `Sources/TakeOff/System/HelpText.swift`; CLAUDE.md should record today's
   non-obvious rules: the global outside-click monitor also reports the activating click on TakeOff's own windows
   (filtered by `OutsideClickMonitor.isClickOnOwnWindow`); refocusing the launcher must wait for TakeOff's own
   deactivation (`handFocusBackAndAwaitDeactivation`), not the other app's activation; companion windows (Settings,
   Help) go through `LauncherCompanionCoordinator`; picker icons use `SmallIconStore`, never `IconCache`).
2. Task 9 (manual acceptance): open-speed timing under 100 ms (Instruments), hidden CPU/memory, no permission prompts
   on TakeOff.app, plus the deferred final-test items (shortcut recorder change, broken history file D10, launch at
   login survives logout, rapid icon clicks, long problem lines). Details in "Final test" and "Add to Task 9" below.
3. Final whole-project review, with every deferred minor from all ledgers under `.superpowers/sdd/`.

**State:** 498 tests pass, `swift build` clean, build/TakeOff.app built and signed (1.0.0). No git: the user commits;
everything from 2026-12-06 is uncommitted. Process the user likes: brainstorm briefly, then for small, clear changes
"no need to plan, just implement" (brief + implementer + one reviewer); subagent-driven for larger work.

**Done and accepted on 2026-12-06 (ledgers under `.superpowers/sdd/`, keep them; ask before deleting):**
- Panel tightening (`2026-12-06-panel-tightening`): title 16 pt, folder 11 pt, panel 900x274, `LauncherLayout`,
  gear bottom-left. Border reverted by the user to 1 pt (73,82,95).
- Launcher stays behind Settings (`2026-12-06-launcher-stays-behind-settings`) + two hand-test focus fixes.
- New app and menu bar icon from the user's icon.png (magnifier); `Scripts/make-menu-bar-icon.swift` re-run.
  icon.png is 1114x1093 (not square, stretched ~2%); build script comment still says 512 px.
- User-chosen top apps (`2026-12-06-user-chosen-top-apps`): Settings "Top apps" section, sheet picker with Filter,
  checkboxes, icons; picks rank in TICK ORDER (user rejected usage order among picks), sides unchanged (1 centre,
  2 right, 3 left); live re-rank; `SmallIconStore` for fast picker icons.
- Help window (`2026-12-06-help-window`): ⓘ right of the gear and a menu item "How to Use TakeOff" before About; held
  over the launcher like Settings; OK button; bold leading labels; "Open apps:" wording.
  `LauncherSettingsCoordinator` was renamed `LauncherCompanionCoordinator` (manages Settings and Help).

**Open, offered to the user, not done:** rename `shouldIgnoreShortcut` / `handsFocusBackOnClose` to is/has names;
Settings already open on another display stays there when floated; picker/icon row don't refresh if the scan
finishes while Settings is open; Return in the picker's Filter field closes the sheet; LauncherPanel centre maths
could use WindowPlacement.

# TakeOff: where we stopped (2026-12-06, help window built)

**FIRST ON RESUME:** help window ACCEPTED by the user (2026-12-06), as were item 4 and all earlier rounds. Ask what's
next: more improvements, or the roadmap (CLAUDE.md + README.md, Task 9 manual acceptance, final whole-project review).

**Help window ("How to Use TakeOff"), built without a formal plan at the user's request:** ⓘ button right of the gear
in the launcher, and a menu item before About. Opens above the launcher with the launcher held open behind it, like
Settings; OK button closes it. The coordinator was generalized: `LauncherSettingsCoordinator` → `LauncherCompanionCoordinator`
(file renamed), managing Settings and Help; the launcher stays held until every companion opened from it is closed;
menu-opened windows float above a held launcher without joining the hold. Brief and ledger:
`.superpowers/sdd/2026-12-06-help-window/`. 495 tests, build clean, app rebuilt.

**Hand checks (not yet done):**
1. ⓘ sits right of the gear; tooltip "How to use TakeOff".
2. ⓘ: help window above the launcher, text readable, shortcut shown is yours; OK (or Return) closes it and the launcher
   takes typing.
3. Gear then ⓘ (both open): close one, launcher stays; close the other, launcher takes typing.
4. With help open from ⓘ, click another app: everything closes and that app stays in front.
5. Right-click menu: "How to Use TakeOff" before "About TakeOff"; opens normally; with the launcher held behind Settings,
   it opens on top (not hidden behind the launcher).

# TakeOff: where we stopped (2026-12-06, top apps built)

**FIRST ON RESUME:** item 4 (user-chosen top apps) ACCEPTED by the user 2026-12-06. Ask what's next: more improvements, or
the remaining roadmap (CLAUDE.md and README.md, Task 9 manual acceptance, final whole-project review).

**Amended after the first hand test (user):** picks rank in the order they were ticked (not by use); usage order only
with the toggle off; sides unchanged (2 right, 3 left); reorder by untick/retick. Picker icons now drawn once, off the
main thread, one at a time (SmallIconStore), to fix the opening/scrolling lag. 477 tests.

**State (before amendment):** 473 tests pass, `swift build` clean, build/TakeOff.app rebuilt. No git: the user commits.
Item 4 built and reviewed: spec `docs/superpowers/specs/2026-12-06-user-chosen-top-apps-design.md`, plan
`docs/superpowers/plans/2026-12-06-user-chosen-top-apps.md`, ledger `.superpowers/sdd/2026-12-06-user-chosen-top-apps/progress.md`.
Settings "Top apps" section (toggle "User sets top used apps (max 10)", "Select apps…" sheet with Filter, checkboxes,
icons, "N of 10", Done). Picks rank first (NameMatcher prioritizedIdentities tier after match quality); open launcher
re-ranks live; picks stored in UserDefaults; moved apps followed, uninstalled dropped at next save.

**Hand checks (not yet done):**
1. Settings shows "Top apps" with the toggle off; ordering unchanged.
2. Toggle on: "Select apps…" and "No apps chosen yet." appear.
3. Sheet: over Settings, Filter works, icons and names, count updates, at ten others grey out, Done closes;
   scrolling with 100+ apps; note Return in Filter closes the sheet (Done is the default button).
4. RISKIEST: gear path (launcher behind Settings): sheet appears ABOVE the launcher (also over a full-screen app);
   each tick moves the app to the centre right away; Done returns to Settings without closing the launcher; close
   Settings and the launcher takes typing. With the sheet open, click another app: both close; reopen gear →
   Select apps… opens normally. Also Cmd-W / Esc with the sheet up.
5. Reopen the launcher: picks first (1 centre, 2 right, 3 left), others by use.
6. Typing: name-start matches lead; picks lead among them.
7. Toggle off/on with the launcher open behind Settings: re-ranks both ways, picks restored.
8. Quit and reopen: toggle and picks remembered; move a picked app to another folder first: still picked.

Known limits (accepted): the sheet and icon row do not refresh if the app scan finishes while Settings is open
(reopen Settings); during a scan the section may say "No apps chosen yet." although picks are stored.

# TakeOff: where we stopped (2026-12-06, later)

**FIRST ON RESUME:** launcher-behind-Settings accepted by the user (2026-12-06). Next:
brainstorm item 4 (user-chosen top 10 apps), including live carousel re-ordering while Settings is open.

**State:** 441 tests pass, `swift build` clean, build/TakeOff.app rebuilt. No git: the user commits.
- Round 2 items 1-3 (panel tightening) done: smaller title (16 pt) and folder line (11 pt), panel 900x274,
  LauncherLayout enum, gear bottom-left. Border REVERTED by the user to 1 pt (73,82,95) after trying 2 pt.
  Ledger `.superpowers/sdd/2026-12-06-panel-tightening/progress.md`.
- "Launcher stays behind Settings" (user asked: gear must not close the launcher; go straight back to launching):
  spec `docs/superpowers/specs/2026-12-06-launcher-stays-behind-settings-design.md`, plan
  `docs/superpowers/plans/2026-12-06-launcher-stays-behind-settings.md`, ledger
  `.superpowers/sdd/2026-12-06-launcher-stays-behind-settings/progress.md` (rulings, deferred minors).
  LauncherSettingsCoordinator (Mediator) in Sources/TakeOff/System; Settings floats at .statusBar+1 when opened
  from the gear; closing it hands focus back, waits for the activation, then the launcher takes typing again.

**Hand-test fixes (2026-12-06):** (a) closing Settings now waits for TakeOff to step down before the launcher takes
typing (was racing TakeOff's own deactivation); (b) the outside-click watcher ignores clicks on TakeOff's own windows
(the activating first click into Settings was reported as outside). Both found with temporary logging, now removed.
User confirmed both work (2026-12-06). Full screen PASS; About PASS. Shortcut while recording PASS. Feature accepted; next is item 4.

**Hand checks (partly done), on build/TakeOff.app:**
1. Gear: launcher stays, Settings appears above it, centred.
2. Click the launcher while Settings is open: Settings stays on top, launcher stays open (first click may only focus it).
3. RISKIEST: close Settings: launcher takes typing at once; Esc returns to the previous app. Repeat ~10x, with Finder
   and with a heavy app (browser/Xcode). Watch for the launcher vanishing just after Settings closes.
4. Gear, then click a window of ANOTHER app: both close, and the clicked app stays in front.
   Also: gear, shortcut, shortcut, click another app: Settings survives.
5. Gear, then shortcut: launcher closes, Settings stays; close it: focus returns to the previous app.
6. Gear, Record, press Shift+Cmd+Space: launcher does not toggle.
7. Full screen: gear opens Settings over it, no Space switch. Variants: Settings already open from the menu on the
   desktop then gear over full screen; gear over full screen then shortcut (does Settings jump or vanish?).
8. Settings from the menu bar: unchanged, focus returns once.
Round 2 items 1-3 checks: name smaller/panel shorter nothing clipped; gear position (may sit ~6 pt higher than the
version text; grey differs slightly). Round 1 checks still outstanding: About four lines; Settings/About centred.

**Offered to the user, not done:** rename `shouldIgnoreShortcut` / `handsFocusBackOnClose` to is/has names (plan
chose them). Settings already open from the menu on another display stays there when the gear floats it.

**Item 4 (next, to brainstorm):** Settings toggle "User sets top used apps (max 10)", default off. On: a box below
shows mini icons of the picks, front and centre when TakeOff opens. Off: today's most-used order. Picks must
re-order the open launcher live (the launcher now stays open behind Settings).

# TakeOff: where we stopped (2026-12-05, end of session)

**FIRST ON RESUME:** ask the user how the latest build/TakeOff.app looks (three checks below), then
"What's next on your improvement list?" Plan each improvement with them before code, as in round 1.

**State:** Tasks 1 to 8 complete. Improvements round 1 (Settings and About polish) is implemented and reviewed;
413 tests pass, `swift build` clean, build/TakeOff.app built and signed (version 1.0.0). No git: the user commits.
- Spec `docs/superpowers/specs/2026-12-05-settings-about-polish-design.md`, plan
  `docs/superpowers/plans/2026-12-05-settings-about-polish.md`, ledger with decisions D14 to D20 and deferred minors
  `.superpowers/sdd/2026-12-05-settings-about-polish/progress.md` (snapshots kept there; ask before deleting).
- Delivered: charcoal Settings (TakeOffColors palette), Test line removed, "(Shift + Cmd + Space)" spelled-out line,
  About TakeOff in the right-click menu (TakeOff Launcher / (c) 2026 Drew D. Lenhart / dd/l software bold / version),
  copyright "(c) 2026 Drew D. Lenhart, dd/l software", Settings and About open centered on the pointer's display,
  cleanup wave (FocusReturningWindowController base class, one modifier table, SwiftUI colour accessors).
- Gear beside "Settings..." left as is (D20): macOS 26 adds it and has no documented opt-out; revisit on macOS 27.

**User hand checks so far (2026-12-05):** menu PASS; Settings dark style and spelled-out line PASS ("love it").
**Still to check on the latest build:** (1) About shows four lines, nothing cut off; (2) Settings and About open at the
exact center of the pointer's display, and an open window chosen again stays where it was dragged; (3) Settings stays
centered when an error line makes it taller.

**Flagged, not done:** LauncherPanel computes its center inline without rounding; it could use WindowPlacement.
Deferred minors for the final review are in both ledgers.

## Next
1. The user's verdict on the three checks above, then their next improvements.
2. Final test (section below), during Task 9.
3. CLAUDE.md and README.md at the project root (details in the Documentation section further down).
4. Task 9 (manual acceptance), then the final whole-project review with the deferred minors.

# (Earlier) where we stopped (2026-12-05: starting improvements)

**FIRST, ASK THE USER:** "What improvements do you want to make?" They have been using TakeOff.app daily
("works really well") and said they have suggestions, starting with the Settings window. Plan each one
with them (options, edge cases) before any code, as with D5 to D7.

**State:** TASKS 1 TO 8 COMPLETE and reviewed. 403 tests pass. `./Scripts/build-app.sh` builds and signs
`build/TakeOff.app`; the user runs it from there. Ledger, decisions D1 to D12, rulings to R46, deferred minors:
`.superpowers/sdd/2026-11-30-takeoff-launcher/progress.md`. KEEP `Spikes/FocusSpike.swift` and `icon.png`.
Ask before deleting anything. No git: the user commits.

## Hand checks

Task 7 (swift run), done 2026-12-02:
- Passed: look, scrolling, search, keys, Return, Return twice opens once, click an icon, no-match keys,
  history order, scroll edge cases, Esc/desktop/Dock/click-away dismiss, focus return, pointer's display
  (top edge), failed-history alert then panel stays open (after fix), hover plate, clear button, Esc clears
  first, version label.
- Not checked by hand: Space change, display unplug, input method, Reduce Motion, duplicate names.

Task 8 (build/TakeOff.app):
- Passed: quiet start with the arrow-T in the menu bar (after the LSUIElement crash fix), Shift+Cmd+Space
  opens and closes, arrow-T click, Settings window looks right, no permission prompt so far.
- STILL TO DO (offered, not yet run; numbers from the hand-check list in task-8-report.md):
  1. Second copy: with TakeOff running, `open -n build/TakeOff.app` shows "TakeOff is already running"; first copy keeps working.
  2. Record a new shortcut in Settings (e.g. Ctrl+Opt+K), it opens the panel, old one stops; Shift-only is refused; restore Shift+Cmd+Space.
  3. D10: with a broken history file, press the shortcut and click the arrow-T while the startup alert is open:
     alert comes forward, panel does not open. Restore history afterwards (commands in the session; use
     separate short lines, a long pasted line broke at `>` once). Delete the `launch-history.unreadable-*.json` it leaves, with permission.
  4. Optional: right-click and Control-click menu (Settings, Rescan, Quit), click-while-open stays closed
     several times quickly, "press it now to test" line, launch at login, folder watch (copy an app into
     ~/Applications), long problem lines in the menu.

## Final test (deferred by the user on 2026-12-05; run during Task 9)

Done 2026-12-05: second copy alert PASS, folder watch PASS, right-click menu PASS, launch at login switched on.
Still to run:
- Shortcut recorder: record e.g. Ctrl+Opt+K, it opens the panel, old one stops; Shift-only refused; restore Shift+Cmd+Space.
- D10: broken history file, shortcut and icon click while the startup alert is open: alert comes forward, panel stays shut. Restore history; delete the `launch-history.unreadable-*.json` it leaves, with permission.
- Launch at login survives a logout/login (TakeOff in the menu bar unprompted).
- Rapid icon clicks while open stay closed; "press it now to test" line; long problem lines in the menu.

## Next after improvements

1. The user's improvements (plan, then implement and review each like a task).
2. CLAUDE.md and README.md at the project root (requested 2026-12-01; details in the old Documentation section below).
3. Task 9 (manual acceptance: Instruments timing under 100 ms, hidden CPU and memory, Safari and the
   three path: games open, permissions on TakeOff.app, update the overview: diagram R25, open questions,
   rulings, Launcher folder now 15+ files).
4. Final whole-project review, with the deferred minors in the ledger.

---
(Earlier state below, kept for reference.)

# TakeOff: where we stopped (2026-12-01)

**State:** STOPPED BY THE USER DURING TASK 7'S REVIEW. Tasks 1 to 6 are complete and reviewed.
Task 7 is implemented but NOT REVIEWED: 334 tests pass (implementer, and rerun by the controller).
The app has never been launched, so nothing on screen has been seen. The review was stopped before
it reported; ignore any partial output. User decisions D1 to D3 are in the ledger and task-7-brief.md.
KEEP `Spikes/FocusSpike.swift`. Ask before deleting anything.

- Design: `docs/architecture/` (approved, ADRs accepted)
- Plan: `docs/superpowers/plans/2026-11-30-takeoff-launcher.md` (approved)
- Ledger, rulings, reviews, mockup sources: `.superpowers/sdd/2026-11-30-takeoff-launcher/`
- Mockup: [redacted] (layout B chosen)
- Execution: subagent-driven, chosen by the user. No git: the user commits. Reviews use folder
  snapshots and `diff -ruN`. Tests after implementation. No UI automation.

## Run the spike

    cd ~/Desktop/current_programs/takeoff-launcher
    swiftc Spikes/FocusSpike.swift -o "$TMPDIR/focus-spike" && "$TMPDIR/focus-spike"

Click-only mode: `FOCUS_SPIKE_MONITOR_ONLY=1 "$TMPDIR/focus-spike"`. Quit with Ctrl+C.

## Checks

| # | Check | Pass | Result |
|---|---|---|---|
| 1 | Type `one` in Notes, Cmd+Shift+Space, type `two`, Esc, type `three` without clicking | Panel shows `You typed: two`; Notes has `onethree` | **Passed** (screenshot, on the older build without the echo label) |
| 2 | Same, opened with the menu bar **T** | Same | **Passed** (log, and user confirmed `three` landed in Notes) |
| 3 | **Open Safari** when behind another window, hidden, minimized | Comes forward all three times | **Passed** (user): opens it; forward from behind another window, hidden (user wrote "ctrl h", taken as Cmd+H), and minimized |
| 4 | Repeat 1 over a full-screen app, then on another Space | Same; no Space switch | **Full screen passed** (user and screenshot). Another Space: user accepted ("i did it on this monitor") |
| 5 | Click the **T** while open | Closes and stays closed | Passed (user: clicking T again closes it) |
| 6 | Flick and lift while moving, over the grey area | Some lines show a nonzero `momentumPhase` | **Passed** (log: gesture ends with phase 8, then momentumPhase 1, 4..., 8) |
| 7 | `FOCUS_SPIKE_MONITOR_ONLY=1 "$TMPDIR/focus-spike"`, then click desktop, window, Dock | Closes every time | **Passed** (user: desktop with Finder in front, Finder window, Dock, desktop with Safari in front; log confirmed click-only mode) |
| 8 | Watch throughout | macOS never asks for a permission | **Passed** (user: none asked). Recheck on TakeOff.app in Task 9, since Terminal's permissions can be inherited |

Also seen: the shortcut opens the panel (user); Esc reaches the panel, swipe phases arrive, and
clicking away closes it through loss of focus (logs).

**Concern resolved by the log:** `appIsActive=true` appears for BOTH the shortcut and the T while the panel
is key, but the frontmost app stays Notes, and by the next open the spike is inactive again. The T does
not activate it differently from the shortcut. The global click monitor also hid a visible panel by
itself once (click target not identified), and the T click logged no WARNING.

**Resolved:** typing works. The field is visible and received `two`. The first report of typing not
working was because the spike does nothing with the text.

**Note:** that screenshot shows the build from before fix round 3, so that process had no focus logging.

## Next

1. (Wheel mice settled: D4, 90 points per line.) Dispatch a fresh Task 7 review (opus) with
   task-7-brief.md, task-7-report.md and task-7-review.diff from the ledger folder. It was the next step.
2. Fix rounds until clean. The base for fixes is the project as it stands; take a fresh snapshot, since
   the session's scratch snapshots may be gone (task-7-review.diff is kept).
3. The user tries it: `swift run TakeOff`, hand checks at the end of task-7-report.md. It summons once at
   startup; there is no shortcut until Task 8. One copy at a time, or two could overwrite history.
4. Task 8, then CLAUDE.md and README.md (below), Task 9, and the final whole-project review.

**Open question for the user:** on a mouse without precise scrolling, one wheel line moves 0.44 items and
snaps back; two advance one item (40 points per line, the implementer's unverified choice). Controller's
recommendation: 90 points per line, so each line advances one item.

**Concerns to settle in review:** an alert takes key status and closes the panel, including a history or
scan alert at startup; Task 8 must handle a shortcut press while an alert is open; composing text may also
filter; the system shadow replaces the prototype's. Summon-to-panel time is not measured.

### Documentation (requested by the user on 2026-12-01)

Create both at the project root after Task 8 and before the final review, so that review covers them.
Write the README from the finished app; update measured numbers after Task 9.

- [ ] `CLAUDE.md`: project guidance for Claude. Build and test commands, module boundaries, rules that
  are not obvious from the code, and pointers to the overview, ADRs and this file. Do not repeat the
  user's global rules.
- [ ] `README.md`: what TakeOff is, requirements, build and install, use (shortcut, menu bar, keys,
  scrolling), settings, where history is stored, privacy (no permissions), troubleshooting,
  architecture summary, tests, and the focus spike.

### Give the Task 7 and 8 implementers (the plan file lacks these)

- Read the ledger's rulings. Those that bind: R12 and R13 (call session.step and so on; motion is
  private(set)), R25 (the Composition Root ranks, then calls icons.prepare), R26, R31, R33, R37.
- Make the search field first responder on every summon. Keep BOTH the mouse-down monitor and
  loss of key status. Redraw only the icon onIconReady names; draw at most nine.
- Menu bar click: copy the spike's technique (panel visibility captured at mouse-down, matched by
  event timestamp; fall back to isVisible for clicks with no mouse-down, such as VoiceOver).
- Magic Mouse on this Mac: phase 4 while moving, phase 8 at lift, then momentumPhase 1, 4..., 8 with
  phase 0. Momentum begins on the very next event.
- NSMouseInRect can miss the top pixel row of a screen; include it when choosing the screen.
- GlobalShortcut.replace with the active shortcut does nothing (R4).
- Names are re-folded on every keystroke: measure with 120 apps before caching anything.

### Add to Task 9

- Safari and the three `path:` games in ~/Applications are listed and open (unverified by anyone).
- Recheck on TakeOff.app that macOS asks for no permission.
- Update the overview: the diagram (R25), open questions 1 to 3 answered yes, and the rulings.
- Deferred minor findings are in the ledger for the final review.
