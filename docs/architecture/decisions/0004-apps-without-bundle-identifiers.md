# 0004. Include apps that have no bundle identifier

- **Status:** Accepted
- **Date:** 2026-11-30
- **Amends:** [0002](0002-launch-history-format.md), which still governs every app that has an identifier

## Problem

ADR 0002 identifies an app by bundle ID plus path. Three script-based game launchers in the user's
`~/Applications` declare an executable but no bundle identifier, so TakeOff would leave out apps the
user owns and report them as damaged forever.

## Decision

An app with no identifier is included when its Info.plist is readable and names an executable that
exists. Its identifier is `path:` followed by its listed path. The user chose this on 2026-11-30.

Fact: a colon is not allowed in a bundle identifier, so these can never collide with a real one. The
history file's schema does not change.

## Options rejected

- **Leave them out (simplest):** no change. It hides apps the user owns and leaves a permanent warning.
- **An empty identifier:** all such apps would share one, so moved-app inheritance could give one
  app's history to another, and the history file rejects empty identifiers.
- **The app's name:** survives a move. Two apps can share a name.

## Consequences

Moving or renaming such an app, or an update that adds an identifier, restarts its usage count. An
app with a missing or unreadable Info.plist, or whose executable is missing, is still reported as
malformed.

## Revisit when

- Apps without identifiers are moved often enough that restarting their counts is noticed.
