# 0001. Separate the core with Ports and Adapters

- **Status:** Accepted
- **Date:** 2026-11-30

## Problem

Matching, ranking, ordering, and motion must be testable without a window, disk, or real clock
(scenario 4), and the interface and app sources are likely to change.

## Decision

Put all logic in `TakeOffCore`, a Swift package that imports only Foundation, and all macOS code in the
`TakeOff` app target. The core declares ports for the catalog, launcher, history, and date.

Fact: a package that does not import AppKit can be built and tested alone. Opinion: for this app the
protection is worth four protocols. The user chose this option on 2026-11-30.

## Options rejected

- **Single-target MVVM (simplest):** fewest files and quickest to ship. Nothing would stop AppKit
  entering the logic, putting scenario 4 at risk.
- **Unidirectional data flow:** whole sessions could be replayed in tests. Every change would touch
  an action, the reducer, and an effect, and errors would become values instead of exceptions.

## Consequences

Core tests run without the interface, and the panel can be replaced alone. Each new kind of outside
data needs a port. Merging the modules later is cheap.

## Revisit when

- A change to one feature repeatedly requires editing a port, its adapter, and its fake together.
- A second front end or process needs the core.
