# 0005. Publish the source; everyone builds their own copy

- **Status:** Accepted
- **Date:** 2026-12-11
- **Supersedes:** [0003](0003-native-unsandboxed-app.md) (its technical choices stand; only "personal" changes)

## Problem

ADR 0003 assumed one user and said to revisit it when anyone else is to install TakeOff. The user has
decided to share TakeOff with others.

## Decision

Publish the source on GitHub under the MIT licence. People clone it and build it themselves with
`./Scripts/build-app.sh`, which ad hoc signs the app. There is no prebuilt download. The app stays
native and unsandboxed, as in ADR 0003.

Facts: an app built on the Mac that runs it carries no quarantine attribute, so Gatekeeper does not
block it; Apple silicon only requires a signature, which ad hoc provides. TakeOff asks for no privacy
permissions, so the ad hoc signature changing with each build resets nothing.

## Options rejected

- **Prebuilt download:** no build step for users. Every user would meet Gatekeeper's "Open Anyway"
  step.

## Consequences

Users need macOS 26 and the Swift 6.2 tools. There is no automatic update: users pull and build again.
A copy moved to another Mac is blocked until "Open Anyway" (README explains).

## Revisit when

- Users ask for a download that opens without building.
- Apple stops allowing ad hoc signed apps to run on the Mac that built them.
