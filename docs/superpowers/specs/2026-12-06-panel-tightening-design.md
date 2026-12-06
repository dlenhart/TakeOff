# Panel tightening (improvements round 2, items 1 to 3)

Approved by the user on 2026-12-06. Item 4 (user-chosen top apps) is a separate design.

## Intent

The launcher panel feels loose: the border is hard to see, the name under the icon is too big, and Settings is
only reachable from the menu bar. Tighten the panel so it looks finished, without changing the big icons.

## Goals

1. **Border stands out.** `LauncherContentView` border goes from 1 pt to 2 pt, and `TakeOffColors.border` becomes a
   lighter grey, sRGB (110, 118, 130). The lighter colour is the controller's call (the user asked for "thicker, gray,
   stands out"); revert to (73, 82, 95) if it reads too bright. `border` is used only by the launcher panel
   (checked 2026-12-06), so Settings and About are unaffected.
2. **Smaller name, shorter panel.** Centered icon stays 128 pt at the same distance from the top (93).
   - Title: 21 pt semibold → 16 pt semibold.
   - Folder line: 12 pt → 11 pt.
   - Title, folder line and search pill move up to close the gap; the pill keeps its size (300 × 44).
   - Panel height: 290 → about 276, keeping roughly the current bottom margin under the pill.
3. **Settings gear in the panel.** SF Symbol `gearshape`, about 13 pt (the size of the gear macOS shows beside
   "Settings…" in the right-click menu), muted grey, tooltip "Settings", bottom-left corner, mirroring the version
   label's inset at bottom right.
   - Click opens the existing Settings window (the one `MenuBarItem` owns), centered on its display as now.
     The panel is dismissed first.
   - Focus returns to the previous app when Settings closes, as today.
   - Must not take first responder (clicking it must not steal the search field's cursor before dismissal).
   - Wiring: the content view reports the click; `LauncherPanel` passes it on; `CompositionRoot` connects it to
     the single Settings window. No second Settings window.

## Non-goals

- No Cmd+, shortcut (offered, not taken).
- No change to the carousel geometry, icon sizes, search pill size, or the version label.

## Approaches

One sensible way for each item: they are constants and one button in an existing view. For the gear wiring,
the alternative of `LauncherPanel` owning or creating a Settings window was rejected: it would duplicate the
window `MenuBarItem` owns and break "one Settings window" (D-series decisions on window placement).

## Tests

Unit tests on the layout numbers: title, folder line, pill, gear and version label lie inside the panel and do not
overlap each other or the centered icon. The look and the gear click are hand checks.

## Left to the builder

Exact vertical positions of the labels and pill, and the final panel height (about 276), as long as the tests above
hold and the bottom margin under the pill stays close to today's 23 pt.
