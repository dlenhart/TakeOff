# Task 9: manual acceptance checklist (2026-12-07)

Run everything on `build/TakeOff.app` started with `open build/TakeOff.app` (not `swift run`, which inherits
Terminal's permissions). Quit any other copy first. Write the result after each item (Pass / Fail + what you saw).
Results go into `docs/architecture/overview.md` at the end (step D).

Already passed earlier and not repeated: second-copy alert, folder watch, right-click menu (2026-12-05); focus spike
checks 1 to 8 (2026-12-01).

## A. Behaviour (run AFTER the improvements list in PROGRESS.md is built; user, 2026-12-07) (the overview's 12 manual checks, plus the deferred items)

**A1. Typing returns where you left off.** In TextEdit type `one`, press ⇧⌘Space, type `two`, press Esc twice, type
`three` without clicking. Pass: TextEdit shows `onethree`.
Result: PASS (user, 2026-12-07: opened the launcher, pressed Esc, typing returned to the previous window).

**A2. Same over other surroundings.** Repeat A1 (a) with TextEdit full screen, (b) on your second display (pointer
there), (c) on another Space. Pass: the panel appears on the pointer's display without switching Space, and the
text lands in TextEdit each time.
Result: PASS over a full-screen app (incl. Settings, How to Use, About over it) and on the second display (user, 2026-12-07); another Space not reported.

**A3. Scrolling.** With an empty search: two-finger swipe sideways, then flick and lift; while it is still coasting,
press Tab. Then use a wheel mouse if you have one (one notch = one app). Pass: smooth motion; Tab during the coast
stops it and moves exactly one app; the centre app ends aligned.
Result: PASS (user, 2026-12-07: Tab, arrows and Shift+Tab move correctly; swiping "perfect").

**A4. Open an app in every state.** Using Return or a click, open Safari when it is (a) not running, (b) running
behind another window, (c) hidden (⌘H), (d) minimised (⌘M). Pass: Safari comes forward with a window each time.
Result: PASS (user, 2026-12-07).

**A5. The `~/Applications` apps.** Search for and open BioShock Remastered, Indiana Jones and the Fate of Atlantis and
Mothmen 1966 Demo (the `path:` apps never checked). Pass: each is listed with its icon and launches. (You can quit
each as soon as it starts.)
Result: PASS (user, 2026-12-07: all three listed; BioShock launches, via Steam as expected).

**A6. Input method.** Add a composing input method (System Settings > Keyboard > Input Sources, e.g. Japanese
Romaji). In the search field type `sa` and watch the underlined composing text, then commit it. Pass: nothing
crashes; filtering happens on committed text (note whether it also filters while composing; either is acceptable,
just record it). Remove the input source afterwards if you don't use it.
Result: SKIPPED (user, 2026-12-07: not testing with a composing input method).

**A7. Reduce Motion.** System Settings > Accessibility > Display > Reduce motion on; repeat A3. Pass: the panel
appears without its open animation and the hover highlight appears without fading; swiping and Tab still work.
(Swipe motion itself follows your fingers either way.) Turn it off again.
(On macOS 26 the switch is in Accessibility > Motion, not Display.)
Result: PASS (user, 2026-12-11: no open animation, no hover fade; swiping and Tab work).

**A8. Shortcut recorder.** Settings > Shortcut: record Ctrl+Opt+K. Pass: Ctrl+Opt+K opens the panel and ⇧⌘Space no
longer does. Then try Shift+K alone: refused with a message. Then record a shortcut another app uses (e.g. ⌘Space
if Spotlight still owns it): note what happens. Finally restore ⇧⌘Space and confirm it works.
Result: PASS (user, 2026-12-07: recorded a couple of combinations, then restored ⇧⌘Space; works great). Shift-alone refusal not separately reported.

**A9. No permission prompts.** Throughout everything here, watch for any macOS privacy prompt (Accessibility, Input
Monitoring, Files and Folders, Automation). Also check System Settings > Privacy & Security > Accessibility and
Input Monitoring: TakeOff should not be listed. Pass: no prompt, not listed.
Result: PASS (user, 2026-12-11: TakeOff.app has not prompted; not listed under Accessibility, Input Monitoring, Files
and Folders or Automation. Earlier prompts came from the Terminal / focus spike runs, not TakeOff.app).

**A10. Dismiss by clicking away.** Open the panel and click (a) the desktop, (b) another app's window, (c) the Dock.
Pass: the panel closes each time, and the clicked thing gets the click.
Result: PASS (user, 2026-12-07: desktop, another window and the Dock all close it).

**A11. Menu bar icon.** Click it: the panel opens. Click it again: it closes and stays closed (no flash). Do the
close click five times quickly in a row. Right-click and Control-click: the menu appears. Pass: as described.
Result: PASS (user, 2026-12-07: opens and closes, quick close clicks fine, "working how i like it").

**A12. Rapid icon clicks.** Open the panel and click an app icon several times quickly. Pass: the app opens once
(or comes forward), the panel closes and stays closed, no second panel.
Result: PASS (user, 2026-12-07: rapid clicks open the app once, nothing odd).

**A13. Broken history file (D10).** Quit TakeOff. In Terminal:

    cd ~/Library/Application\ Support/TakeOff
    cp launch-history.json ~/Desktop/launch-history.backup.json
    echo "not json" > launch-history.json

Open TakeOff. While the startup alert is up, press ⇧⌘Space and click the menu bar icon. Pass: the alert comes
forward, the panel stays shut; after OK, the menu bar shows the warning sign and the menu's Problems section explains
it; a `launch-history.unreadable-<timestamp>.json` sits in the folder. Then restore: quit TakeOff,
`cp ~/Desktop/launch-history.backup.json launch-history.json`, and delete the `unreadable` file and the backup
yourself (or tell me to). Start TakeOff: your usual top apps are back.
Result: PASS with one accepted difference (user, 2026-12-11): alert explained the problem and gave the kept file's
path; warning sign and Problems section shown; `unreadable` file created; restore worked. DIFFERENCE: the launcher
opened while the startup alert was up (D10 expected it to stay shut); the user is OK with this, no change.

**A14. Long problem lines.** Make a problem with a long text, e.g. during A13 or by making an app folder unreadable
(`chmod 000 ~/Applications`, choose Rescan Applications, then `chmod 755 ~/Applications`). Pass: the menu's
Problems lines are readable (wrapped or truncated, not clipped mid-word off screen).
Result: PASS (user, 2026-12-11, during A13: the history problem wraps cleanly over five lines).

**A15. Launch at login survives logout.** With Launch at login on in Settings, log out and back in. Pass: TakeOff is
in the menu bar without you starting it, and ⇧⌘Space works.
Result: PASS (user, 2026-12-11): icon in the menu bar after login, started 08:40:42 in the login minute. The first
⇧⌘Space right after login did not open the panel while many apps were still opening and a password prompt (from
Claude's `sfltool` check) was up; after clicking the icon, panel and shortcut worked normally. Accepted by the user.

## B. Measurements (Global Constraints)

**B1. Hidden CPU and memory (the user's main concern: memory while dormant).** Use TakeOff normally for a minute, close the panel, wait 2 minutes. In Activity Monitor
find TakeOff: % CPU and Memory columns; also the CPU tab's "Idle Wake Ups". Pass: 0.0% CPU at rest, near-zero idle
wake ups, memory under 60 MB. Record the numbers.
Result: CPU PASS (0.0% idle). Leaks PASS (0 in 6 checks over an hour). Memory FAIL: flat while idle, but steps up
with use to 78 MB (target 60) because closed windows are kept; fix agreed, see PROGRESS.md item 1. Re-measure after it.
Re-measured 2026-12-07 after the memory fix (2c + 2d): 50 MB footprint, perfectly flat for 30 min idle (09:32-10:02),
CPU 0.0% throughout; memory PASS. `leaks`: 2 leaks / 112 bytes, constant across 4 checks (not growing; source not
yet identified, needs a run started with MallocStackLogging=1).

**B2. Scrolling frames.** Instruments > Animation Hitches template, target TakeOff, record while swiping and
flicking for ~10 s. Pass: no hitches (or only ones you can't see). Record the hitch count.
Result: PASS by feel (user: "scrolling is perfect for me"); Instruments not run.

**B3. Shortcut-to-panel time under 100 ms: DROPPED by the user (2026-12-07), not interested in measuring it;
the 500-app test is optional and was not run.**

## C. Questions to answer while testing

- Open question 4: should uninstallers and helper apps found in nested folders be hidden? (v1 shows them, ranked low.)
- Open question 5: do the 14-day half-life and one-app-per-90-points scroll feel right?

Answers (user, 2026-12-07): Q4: hide uninstallers, and hide helper apps too (design pending, see PROGRESS.md
improvements item 2e). Q5: ranking feels fine; scrolling "perfect".

## D. After the checks (Claude does this)

Update `docs/architecture/overview.md`: measured numbers; open questions 1 to 3 answered yes (spike); answers to 4 and
5; the diagram for R25 (Composition Root ranks, then prepares icons); the rulings; the Launcher folder's size; remove
the "press it now to test" line (that Settings feature was removed). Then update README if numbers are quoted, and
PROGRESS.md.
Result: DONE (2026-12-07). README quotes no numbers, so it needed no change.
