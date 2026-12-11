# TakeOff: where we are (2026-12-11)

Read this first when resuming. Earlier session-by-session notes are in git history.

## State

- **Version 1.0.0**, feature-complete. 528 tests pass; `swift build` clean. The user runs `build/TakeOff.app` daily.
- **Release model (ADR 0005):** open source on GitHub under MIT, source only: users build it with
  `./Scripts/build-app.sh` (ad hoc signed). Contributions are open (`CONTRIBUTING.md`).
- **Done:** Tasks 1 to 8 of the original plan; improvement rounds (Settings and About polish, panel tightening,
  launcher stays behind Settings, user-chosen top apps, How to Use window with an About button, hidden uninstallers
  and background-only helpers, memory: companion windows released on close and icon cache emptied on memory
  pressure, menu-window focus fix); Clean Code pass; final code review and security review with fixes
  (`O_NOFOLLOW` on the lock file); `docs/architecture/overview.md` updated with the Task 9 results.

## Next

1. **Finish Task 9** on a fresh `build/TakeOff.app`, built the way a user who cloned the repo would build it. Steps
   and results so far: `docs/superpowers/plans/2026-12-07-task-9-acceptance.md`. Left: **A7** (Reduce Motion),
   **A9** (no permission prompts), **A13 + A14** (broken history file, long problem lines), **A15** (launch at login
   survives logout). A6 was skipped by the user; A2's "another Space" was not tried.
2. **The user makes the GitHub repo public** (the user does this; commit-author email accepted as is).

## Later (wanted, not scheduled)

- **Hidden apps picker** in Settings: tick any app to hide it, reusing the top-apps picker sheet (Filter, checkboxes,
  `SmallIconStore` icons); stored in `UserDefaults` like the top-app picks. Decide what happens when a hidden app is
  also a ticked top app. Could offer "show anyway" for apps the "uninstall" rule hides by mistake.
- **2 leaks / 112 bytes** reported by `leaks`, constant (not growing). Find the source with a run started with
  `MallocStackLogging=1`.

## Known issues and accepted limits

- The "uninstall" name rule also hides apps like "App Cleaner & Uninstaller" (the user's chosen rule).
- `FocusHandback.handFocusBackAndAwaitDeactivation` waits for deactivation without a timeout (never seen to hang;
  changing it would need focus retesting). A refused activation is not reported (TODO in `FocusHandback.swift`).
- The top-apps picker and icon row don't refresh if a rescan finishes while Settings is open (reopen Settings).
- Return in the picker's Filter field closes the sheet (Done is the default button).
- Settings already open on another display stays there when the launcher's gear floats it.
- macOS 26 adds a gear icon next to "Settings…" in the menu, with no documented opt-out (D20); revisit on macOS 27.
- `icon.png` is 1114 x 1093 (not square) and the build script comment says 512 px.

## Measurements (2026-12-07)

50 MB footprint, flat while idle; 0.0% CPU at rest; scrolling smooth (Instruments not run). The under-100 ms
shortcut timing was dropped by the user.

## Where things are

- Design: `docs/architecture/overview.md`, ADRs in `docs/architecture/decisions/`.
- Specs and plans per feature: `docs/superpowers/specs/`, `docs/superpowers/plans/`.
- Ledgers with rulings (R-numbers), user decisions (D-numbers) and deferred minor findings (local, git-ignored):
  `.superpowers/sdd/<date>-<feature>/progress.md`.

## Working rules for Claude

- Never launch, quit or relaunch TakeOff: the user starts and stops it. Rebuild, measure and read logs only.
- The user commits. Ask before deleting anything (keep `Spikes/FocusSpike.swift` and `icon.png`).
- End each change with a list of hand checks for the user.
