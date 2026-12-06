# Launcher stays open behind Settings (round 2, follow-up)

Approved by the user on 2026-12-06. Live re-ordering of the carousel when Settings changes belongs to item 4
(user-chosen top apps) and is out of scope here; this change is what lets it be seen.

## Intent

The gear in the launcher opens Settings, but the launcher closes. The user wants to go straight back to launching
after changing a setting, so the launcher stays open behind Settings when Settings was opened from the gear.

## Goals (as approved)

1. **Gear click:** the launcher stays visible. Settings opens above it, centered on the launcher's display.
2. **While Settings is open (from the gear):**
   - Clicks inside Settings, or on the launcher itself, do not close the launcher.
   - A click outside both (in another app) closes both.
   - The shortcut closes the launcher; Settings stays, as an ordinary window.
3. **Closing Settings:** focus returns to the app the user was in, and the launcher becomes key again with the
   cursor in the search field, showing what it showed before. The end state equals a normal summon.
4. **Settings from the menu bar:** unchanged; closing it returns focus to the previous app.
5. **Shortcut recorder:** while Settings is recording a new shortcut, a press of the current shortcut does not toggle
   the launcher (true for both ways of opening Settings).
6. Settings stays above the launcher even when the launcher is clicked (the launcher floats at status-bar level).
7. Over a full-screen app, Settings opened from the gear appears over it without a Space switch (a Space switch
   would dismiss the launcher).

## Non-goals

- Live carousel updates from Settings (item 4).
- Any change to About.

## Approaches

- **Mediator (chosen):** a `LauncherSettingsCoordinator` owned by `CompositionRoot` coordinates the launcher panel,
  the presenter and the Settings window, which stay unaware of each other. Unit-testable through small protocols.
- Teach `LauncherPanel` about `SettingsWindow` directly: rejected, couples two views and the menu bar path.
- Lower the launcher's level while Settings is open instead of raising Settings: rejected, the launcher's
  status-bar level is what keeps it above full-screen apps.

## Left to the builder

Exact window level for floating Settings (one above the launcher's), and how to wait for the previous app's
activation before making the launcher key again (must not race the activation into a loss of key status).
