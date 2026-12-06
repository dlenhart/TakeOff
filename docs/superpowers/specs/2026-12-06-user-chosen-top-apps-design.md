# User-chosen top apps (improvement item 4)

Agreed with the user on 2026-12-06.

## Intent

TakeOff orders the carousel by how often each app is opened. Some users want to choose the apps that sit front and
centre themselves. Give them a simple way to pick up to ten apps in Settings; when they do, those apps always come
first. The user's words: "I just want a simple way for users to select their top 10."

## Goals

1. **Settings section "Top apps"**, below "Shortcut", styled like the existing rows:
   - A toggle, **"User sets top used apps (max 10)"**, off by default.
   - When on: a row "Choose up to ten apps" with a **"Select apps…"** button on the right (styled like the
     shortcut button), and below it a row of small icons of the current picks with a count ("6 of 10").
     No picks yet: the row says so instead of showing icons.
   - When off: only the toggle shows.
2. **App list**, opened by "Select apps…", as a **sheet on the Settings window** (not a new window):
   - A search field at the top, filtering by name the same way the launcher does (word starts, case and accents
     ignored).
   - One row per app the scan found: checkbox, the app's icon, the app's name; sorted by name.
   - At ten picks, unticked checkboxes are disabled until one is unticked. A count "N of 10" and a **Done** button.
   - Changes apply as boxes are ticked (no Cancel); Done closes the sheet.
3. **Ordering**, when the toggle is on and there are picks:
   - Picks come before every other app, **in the user's own order** (amended 2026-12-06, see below): the first app
     ticked is rank 1 (centre), the second rank 2, and so on. Usage does not reorder picks.
   - The rest follow in today's usage order. The carousel arrangement is unchanged (rank 1 centre, 2 right, 3 left,
     and so on outward).
   - While typing in the launcher, match quality still comes first (name start before later word start); within the
     same quality, picks come before others.
   - Toggle off: ordering is exactly as today. Picks stay saved, so turning the toggle on again restores them.
4. **Live update:** with the launcher open behind Settings (gear path), ticking or unticking a box, or flipping the
   toggle, re-orders the open launcher immediately. The carousel recentres on the new rank 1; typed text is kept.
5. **Storage:** the toggle and the picks persist across restarts (UserDefaults, like the shortcut).
6. **Uninstalled or moved picks:** a pick whose app is no longer in the scan drops out of the icons, the count and the
   ordering. It is kept in storage only while it might come back via a rescan (builder's call: drop it at the next
   save, or keep it; either way it must never count toward the ten if it is not installed). A pick whose path is gone
   but whose bundle identifier matches exactly one scanned app follows that app (the app was moved).

## Non-goals

- No manual drag-to-arrange of picks (option (b) declined: usage orders the picks).
- No picking from the launcher (right-click) — Settings only.
- No new top-level window.

## Anti-goals

- Anything that reopens the focus and window-level problems fixed on 2026-12-06: the list must live inside the
  Settings window (a sheet), so the launcher-behind-Settings logic does not change.
- Settings becoming tall or cramped with a 100+ row list.

## Approaches

- **List location:** sheet on Settings (chosen) — rides the Settings window's level and focus; vs. a separate window
  (needs its own floating and hold logic, rejected by the user: "without having to deal with new windows and focus
  issues"); vs. inline list (too tall).
- **Ranking:** an explicit "picked" tier in the core ordering (chosen) — readable and testable; vs. a large score bonus
  (magic number, hides the rule).

## Constraints

- Existing core sort order lives in `TakeOffCore/NameMatcher.swift` (quality, score, folded name, name, path). The
  picked tier slots in after quality and before score. `TakeOffCore` stays free of AppKit.
- `SlotArrangement` and `CarouselGeometry` do not change.
- Icons in the list are small (about 20 to 24 pt). The launcher's `IconCache` has a byte limit and a single
  `onIconReady` consumer (the panel); the list must not evict the launcher's icons or take over that callback.
- The scan result is `CatalogMonitor.state` (`.ready(CatalogSnapshot)`); the list shows `.loading`/`.failed` states
  as a line of text, not an empty list.
- Settings currently has width 460 and sizes to content; the sheet may be taller (about 500 pt) and scrolls.
- No git; tests after implementation; no UI automation. User code rules apply (names, is/has booleans, doc comments,
  fail fast).

## Left to the builder

- How the presenter re-ranks an open launcher (a new presenter method alongside `catalogDidChange`), and where picks
  are read from when scores are computed (`LaunchService` or the presenter/composition root).
- Icon source for the list (e.g. `NSWorkspace.icon(forFile:)` per row, lazily) as long as the constraint above holds.
- Storage format of picks (e.g. JSON of `ApplicationIdentity`).

## Amendment (2026-12-06, after the first hand test)

The user saw Brave (ticked last, most used) in the centre and rejected usage ordering among picks: "the user should
select this and it goes like this ... if they toggle it off, THEN do the normal sorting for most used."

- **Order of picks = the order they were ticked** (stored order). The first ticked is rank 1. To change the order the
  user unticks and ticks again (no drag; option chosen by the user). The icon row in Settings already shows that
  order, left to right.
- **Carousel sides unchanged:** rank 1 centre, rank 2 right, rank 3 left, and so on (user chose to keep this).
- **Typing:** match quality first; within one quality, picks first in the user's order, then the rest as today.
- **Picker speed:** opening the sheet and scrolling lagged. Measured on the user's Mac: `NSWorkspace.icon(forFile:)`
  for 113 apps takes about 150 ms, but the first draw of each icon at small size costs about 13 ms (1.5 s for all),
  because the image carries up to 32 representations up to 2048 px, and the sheet re-created and redrew icons on the
  main thread for every visible row and every re-render. Fix: draw each small icon once off the main actor (as
  `IconDecoder.system` already does for the launcher) into a small bitmap, keep it by identity, and show a blank
  placeholder until it is ready. The icon row in Settings uses the same store.
