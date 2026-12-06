# 0002. Store daily launch counts by bundle ID and path

- **Status:** Accepted
- **Date:** 2026-11-30

## Problem

Ordering depends on history that cannot be recreated once lost. The ranking formula is likely to
change, so the stored data must outlive it. Bundle IDs are not unique: one occurs twice on this Mac.

## Decision

Store versioned JSON holding launch counts per app per UTC day, identified by bundle ID plus path.
Use the path as listed in the folder, not its resolved target, because Safari's target is
system-managed. Merge duplicate listings by resolved path when scanning.

When a stored path no longer exists and exactly one installed app has that bundle ID, and that app
has no history of its own, it inherits the history. With several candidates nothing is inherited.

Days older than 180 are pruned on save. At a 14-day half-life, one launch that old contributes
about 0.0001, so pruning does not visibly change the ordering (opinion on the threshold).

## Options rejected

- **One decayed score per app (simplest):** smallest file. Changing the formula would lose history.
- **Every launch timestamp:** most flexible. It grows with use and stores more about the user's day
  than ranking needs.
- **SQLite:** safe partial updates. Not justified for one small document with one writer.
- **Bundle ID alone:** survives moves. It merges two copies of the same app.

## Consequences

Formula changes need no migration. Time-of-day ranking is impossible. Changing identity or the
schema requires a version increase and a migration.

## Revisit when

- Saving takes more than 10 ms.
- A wanted feature needs time of day or launch sequence.
