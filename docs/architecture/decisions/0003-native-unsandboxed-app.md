# 0003. Build a native, unsandboxed, personal app

- **Status:** Accepted
- **Date:** 2026-11-30

## Problem

TakeOff needs a global shortcut, a panel that takes typing without activating the app, and swipe and
momentum phases, all without privacy permissions (scenarios 1 to 3). It is assumed to be for one person.

## Decision

Build one resident Swift menu bar app for macOS 26 or later, unsandboxed and locally signed. Use an
AppKit non-activating panel and carousel, SwiftUI for settings, and `RegisterEventHotKey` for the
shortcut.

Facts, from the installed SDK: `NSPanel` supports a non-activating style, `NSEvent` exposes
`momentumPhase`, and the hotkey call reports only conflicts between two exclusive registrations.
Opinion: AppKit gives more direct control over motion than SwiftUI. The user chose Swift.

## Options rejected

- **SwiftUI throughout (simplest):** least interface code. Less direct access to scroll phases and
  panel focus, on which scenarios 2 and 3 depend.
- **Event tap for shortcuts:** allows multi-step sequences. Requires a privacy permission.
- **Sandboxed App Store app:** easiest distribution. Constrains folder access for no personal benefit.
- **Electron:** the web prototype's approach. Larger resident cost, and native code is needed anyway.

## Consequences

Direct access to the needed macOS features. TakeOff must stay running. Carbon's hotkey API is old,
though isolated in `GlobalShortcut`. Distribution later requires signing, notarization, and updates.

## Revisit when

- Anyone else is to install TakeOff.
- Apple removes or deprecates `RegisterEventHotKey`.
- The focus spike in the overview fails.
