# Panel Tightening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 2 pt lighter border, a smaller name under the icon with a shorter panel, and a Settings gear in the panel's bottom-left corner.

**Architecture:** The panel's hand-placed frames move out of `LauncherContentView` into a pure `LauncherLayout` enum, so the numbers are unit-testable without a window. The gear is a button in the content view whose click travels content view → `LauncherPanel` → `CompositionRoot`, which becomes the single owner of the Settings window (moved out of `MenuBarItem`).

**Tech Stack:** Swift 6, AppKit, Swift Testing (`import Testing`, `@Test`, `#expect`), SwiftPM. Build `swift build`, test `swift test`, app `./Scripts/build-app.sh`.

**Spec:** `docs/superpowers/specs/2026-12-06-panel-tightening-design.md`

## Global Constraints

- No git: never run `git commit`; the user commits. Snapshot-and-diff review as in earlier rounds.
- Centered icon stays 128 pt, its center 93 pt from the panel top. `CarouselGeometry` is not touched.
- Search pill stays 300 × 44, horizontally centered. Version label unchanged (11 pt, bottom-right, 14 pt inset).
- Border 2 pt, `TakeOffColors.border` = sRGB (110, 118, 130), alpha 1.
- Title 16 pt semibold; folder line 11 pt.
- Gear: SF Symbol `gearshape`, about 13 pt, `TakeOffColors.mutedText`, tooltip "Settings", accessibility label "Settings", bottom-left with the version label's 14 pt inset; `refusesFirstResponder = true`.
- Exactly one `SettingsWindow` instance in the app.
- No UI automation or screenshots; looks are hand checks.

## Review Focus

1. **Clicking the gear while the panel is key** — Settings must open and the panel must close; no state where both stay up or the panel reopens. Test: wiring test in Task 2 (dismiss called, then show).
2. **A long app name at 16 pt** — still truncates in the middle inside the panel; the title frame must not shrink in width. Test: Task 1 `titleAndFolderSpanThePanelWidthMinusMargins`.
3. **Duplicate-name folder line** — must still fit between title and pill after moving everything up. Test: Task 1 `framesStackWithoutOverlap`.
4. **Gear vs. version label vs. pill at the bottom** — no overlap, all inside the panel. Test: Task 1 `bottomRowItemsStayInsideAndApart`.
5. **Settings from the menu after opening it from the gear (and vice versa)** — same window, keeps its dragged position (round-1 behavior). Enforced by the `MenuBarItem` init change in Task 2, plus hand check 5.

---

### Task 1: LauncherLayout, border, smaller labels, shorter panel

**Files:**
- Create: `Sources/TakeOff/Launcher/LauncherLayout.swift`
- Modify: `Sources/TakeOff/Launcher/LauncherContentView.swift` (use `LauncherLayout` for every frame; `panelSize` forwards to it or is replaced at its call sites, `LauncherPanel.swift` included)
- Modify: `Sources/TakeOff/Appearance/TakeOffColors.swift` (`border` value; doc comment no longer says "thin")
- Test: `Tests/TakeOffTests/LauncherLayoutTests.swift`

**Interfaces:**
- Produces (all in flipped coordinates, origin top-left, `@MainActor`-free pure values):
  ```swift
  enum LauncherLayout {
      static let panelSize: NSSize          // width 900, height 274
      static let cornerRadius: Double       // 28 (unchanged)
      static let borderWidth: Double        // 2
      static let iconCenterFromTop: Double  // 93 (unchanged)
      static let titleFrame: NSRect         // x 18, y 165, w 864, h 20
      static let titleFontSize: Double      // 16
      static let folderFrame: NSRect        // x 18, y 186, w 864, h 14
      static let folderFontSize: Double     // 11
      static let searchPillFrame: NSRect    // x 300, y 206, w 300, h 44
      static let cornerInset: Double        // 14
      static let settingsButtonFrame: NSRect // x 14, y 240, w 20, h 20
  }
  ```
  Bottom margin under the pill: 274 − 250 = 24 (today 23). The builder may nudge y values by a point or two if the
  hand check asks for it, as long as the tests hold. The version label keeps computing its origin from its fitted
  size, using `panelSize` and `cornerInset`.

- [ ] **Step 1: Write the tests** in `LauncherLayoutTests.swift` (Swift Testing, `@testable import TakeOff`):
  - `panelIsShorterAndKeepsItsWidth`: `panelSize == NSSize(width: 900, height: 274)`.
  - `centeredIconIsUnchanged`: `iconCenterFromTop == 93`; icon bottom `93 + CarouselGeometry.centeredIconSize / 2` (157) `<= titleFrame.minY`.
  - `framesStackWithoutOverlap`: `titleFrame.maxY <= folderFrame.minY`, `folderFrame.maxY <= searchPillFrame.minY`, `searchPillFrame.maxY < panelSize.height`.
  - `titleAndFolderSpanThePanelWidthMinusMargins`: both have `minX == 18` and `width == panelSize.width - 36`.
  - `searchPillKeepsItsSizeAndIsCentered`: size 300 × 44, `midX == panelSize.width / 2`.
  - `bottomRowItemsStayInsideAndApart`: panel bounds contain `settingsButtonFrame`; `settingsButtonFrame.minX == cornerInset`, `settingsButtonFrame.maxY == panelSize.height - cornerInset`; it does not intersect `searchPillFrame`.
  - `borderIsTwoPoints`: `borderWidth == 2`.

- [ ] **Step 2: Run** `swift test --filter LauncherLayoutTests`. Expected: build failure, `LauncherLayout` not found.

- [ ] **Step 3: Implement** `LauncherLayout` with the values above, then make `LauncherContentView` read from it:
  title font `.systemFont(ofSize: LauncherLayout.titleFontSize, weight: .semibold)`, folder font
  `.systemFont(ofSize: LauncherLayout.folderFontSize)`, `layer?.borderWidth = LauncherLayout.borderWidth`, pill frame
  from `searchPillFrame` (its inner subviews keep their pill-relative frames). Set `TakeOffColors.border` to
  `NSColor(srgbRed: 110 / 255, green: 118 / 255, blue: 130 / 255, alpha: 1)`.

- [ ] **Step 4: Run** `swift test`. Expected: all tests pass (413 before this round plus the new ones); `swift build` has no warnings.

- [ ] **Step 5: Leave uncommitted** for the user.

---

### Task 2: Settings gear and single Settings window owner

**Files:**
- Modify: `Sources/TakeOff/Launcher/LauncherContentView.swift` (gear button)
- Modify: `Sources/TakeOff/Launcher/LauncherPanel.swift` (forward the click)
- Modify: `Sources/TakeOff/CompositionRoot.swift` (own the Settings window, wire panel and menu bar item)
- Modify: `Sources/TakeOff/System/MenuBarItem.swift` (take the window instead of making it)
- Test: `Tests/TakeOffTests/CompositionRootTests.swift`, `Tests/TakeOffTests/LauncherPanelPartsTests.swift`

**Interfaces:**
- Consumes: `LauncherLayout.settingsButtonFrame` (Task 1).
- Produces:
  - `LauncherContentView.onSettingsButton: (() -> Void)?` and `let settingsButton: NSButton` (internal, for tests).
  - `LauncherPanel.onOpenSettings: (() -> Void)?`, set to the content view's callback in `connectInput()`.
  - `CompositionRoot`: `private(set) lazy var settingsWindow = SettingsWindow(settings: settings, problems: problems)`;
    `func openSettingsFromPanel()` = `presenter.dismiss()` then `settingsWindow.show()`. `connectPanel()` sets
    `panel.onOpenSettings = { [weak self] in self?.openSettingsFromPanel() }`.
  - `MenuBarItem.init(presenter:settingsWindow:catalog:problems:)` — the `settings` parameter is replaced by
    `settingsWindow: SettingsWindow`; `MenuBarItem` no longer stores `Settings`. `openSettings()` calls `settingsWindow.show()`.

- [ ] **Step 1: Write the tests**
  - `LauncherPanelPartsTests` → new suite `SettingsButtonTests`:
    - `sitsInTheBottomLeftCornerAndNeverTakesTheCursor`: a `LauncherContentView(icons: IconCache())` has
      `settingsButton.frame == LauncherLayout.settingsButtonFrame`, `settingsButton.refusesFirstResponder`,
      `settingsButton.toolTip == "Settings"`, `settingsButton.image?.accessibilityDescription == "Settings"`.
    - `clickReportsSettings`: set `onSettingsButton` to flip a flag; `settingsButton.performClick(nil)`; `#expect(flag)`.
  - `CompositionRootTests` (use the file's existing root-building helper):
    - `openingSettingsFromThePanelDismissesTheLauncherFirst`: summon via `presenter.toggle()` so `presenter.isOpen`;
      call `openSettingsFromPanel()`; `#expect(!presenter.isOpen)`. (Showing the window itself is a hand check.)
    - One shared window is enforced by the compiler, not a test: `MenuBarItem` can only receive the window, and
      `CompositionRoot` is the only place that creates a `SettingsWindow` (reviewer greps for `SettingsWindow(`).

- [ ] **Step 2: Run** `swift test --filter "SettingsButtonTests|CompositionRootTests"`. Expected: build failure (missing members).

- [ ] **Step 3: Implement the button** in `LauncherContentView`: `NSButton`, image
  `NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")` with
  `.withSymbolConfiguration(.init(pointSize: 13, weight: .regular))`, `imagePosition = .imageOnly`, `isBordered = false`,
  `contentTintColor = TakeOffColors.mutedText`, `toolTip = "Settings"`, `refusesFirstResponder = true`, frame
  `LauncherLayout.settingsButtonFrame`, target/action calling `onSettingsButton`. Same pattern as `configureClearButton`.

- [ ] **Step 4: Implement the wiring**: `LauncherPanel.connectInput()` forwards `launcherContentView.onSettingsButton`
  to `onOpenSettings`; `CompositionRoot` gains `settingsWindow` and `openSettingsFromPanel()`, sets it in
  `connectPanel()`, and passes `settingsWindow` to `MenuBarItem`. Dismiss before show: the panel would close anyway on
  losing key, but explicit dismissal keeps the order deterministic and the panel's scroll and search state reset.

- [ ] **Step 5: Run** `swift test` and `swift build`. Expected: all pass, no warnings. Then `./Scripts/build-app.sh`
  succeeds and signs `build/TakeOff.app`.

- [ ] **Step 6: Leave uncommitted** for the user.

## Hand checks (user, on build/TakeOff.app)

1. Border clearly visible all round, 2 pt, not too bright.
2. Name under the icon smaller; panel shorter; nothing clipped. Find two apps with the same name if any, check the folder line.
3. Gear bottom-left, about the menu's gear size, tooltip "Settings" on hover.
4. Click the gear: panel closes, Settings opens centered on that display; close Settings and typing goes back to the previous app.
5. Open Settings from the gear, drag it, open from the right-click menu: same window stays where dragged.
