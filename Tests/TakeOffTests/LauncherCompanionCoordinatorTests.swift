import AppKit
import Testing
@testable import TakeOff

@MainActor
struct LauncherCompanionCoordinatorTests {
    @MainActor
    private final class FakeLauncher: HoldableLauncher {
        var isOpen = true
        var isHeldOpen = false
        var takeTypingAgainCount = 0
        var eventLog: EventLog?
        func takeTypingAgain() {
            takeTypingAgainCount += 1
            eventLog?.events.append("takeTypingAgain")
        }
    }

    @MainActor
    private final class FakeCompanionWindow: LauncherCompanionWindow {
        var isVisible = false
        var isRecording = false
        var isFloatingAboveLauncher = false
        var isHandingFocusBackOnClose = true
        var onClose: ((NSRunningApplication?) -> Void)?
        var previousApplication: NSRunningApplication?
        var showCount = 0
        var closeCount = 0
        /// The apps passed to `show(handingFocusBackTo:)`, in order.
        var takenOverApplications: [NSRunningApplication?] = []
        var eventLog: EventLog?
        var name = ""
        /// Set to make `show()` fail to appear, as the real window does with no screen.
        var isFailingToShow = false
        func show() {
            showCount += 1
            eventLog?.events.append("show \(name)")
            if !isFailingToShow { isVisible = true }
        }
        func show(handingFocusBackTo application: NSRunningApplication?) {
            show()
            takenOverApplications.append(application)
        }
        var wasHandingFocusBackWhenClosed: Bool?
        /// Closes as the real window does: the flag is read first, then `onClose` runs.
        func close() {
            closeCount += 1
            eventLog?.events.append("close \(name)")
            wasHandingFocusBackWhenClosed = isHandingFocusBackOnClose
            onClose?(NSRunningApplication.current)
        }
    }

    @MainActor
    private final class Parts {
        let launcher = FakeLauncher()
        let window = FakeCompanionWindow()
        let helpWindow = FakeCompanionWindow()
        let aboutWindow = FakeCompanionWindow()
        let log = EventLog()
        var pendingThen: [@MainActor () -> Void] = []
        var cancelCount = 0
        var handedBackTo: [NSRunningApplication?] = []
        let coordinator: LauncherCompanionCoordinator

        init() {
            let launcher = launcher
            launcher.eventLog = log
            let log = log
            // The coordinator is built in the initializer body below, so the closure reaches the recording through a box.
            let box = Box()
            coordinator = LauncherCompanionCoordinator(launcher: launcher, windows: [window, helpWindow, aboutWindow]) { application, then in
                log.events.append("handFocusBack")
                box.parts?.handedBackTo.append(application)
                box.parts?.pendingThen.append(then)
                return { box.parts?.cancelCount += 1 }
            }
            box.parts = self
        }

        final class Box { weak var parts: Parts? }
    }

    private let application = NSRunningApplication.current

    @Test func gearHoldsTheLauncherAndFloatsSettings() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        #expect(parts.launcher.isHeldOpen)
        #expect(parts.window.isFloatingAboveLauncher)
        #expect(!parts.window.isHandingFocusBackOnClose)
        #expect(parts.window.showCount == 1)
    }

    @Test func gearWithSettingsAlreadyOpenHoldsTheLauncherAndFloatsSettings() {
        let parts = Parts()
        parts.window.isVisible = true
        parts.coordinator.openFromLauncher(parts.window)
        #expect(parts.launcher.isHeldOpen)
        #expect(parts.window.isFloatingAboveLauncher)
        #expect(!parts.window.isHandingFocusBackOnClose)
        #expect(parts.window.showCount == 1)
    }

    @Test func closingSettingsHandsFocusBackThenRefocusesTheLauncher() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let onClose = try #require(parts.window.onClose)
        onClose(application)
        #expect(parts.log.events == ["handFocusBack"])
        #expect(parts.handedBackTo.first == application)
        #expect(parts.launcher.takeTypingAgainCount == 0)
        #expect(parts.launcher.isHeldOpen)
        parts.pendingThen.forEach { $0() }
        #expect(parts.log.events == ["handFocusBack", "takeTypingAgain"])
        #expect(!parts.launcher.isHeldOpen)
        #expect(!parts.window.isFloatingAboveLauncher)
        #expect(parts.window.isHandingFocusBackOnClose)
    }

    @Test func closingSettingsAfterTheLauncherClosedMakesNoCoordinatorHandBack() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.launcher.isOpen = false
        parts.coordinator.launcherDidClose()
        let onClose = try #require(parts.window.onClose)
        onClose(application)
        // The window, as the single owner of the hand-back, does it.
        #expect(parts.log.events.isEmpty)
        #expect(parts.launcher.takeTypingAgainCount == 0)
    }

    @Test func closingMenuOpenedSettingsMakesNoCoordinatorHandBack() throws {
        let parts = Parts()
        parts.window.isVisible = true
        let onClose = try #require(parts.window.onClose)
        onClose(application)
        #expect(parts.log.events.isEmpty)
    }

    @Test func refocusIsSkippedWhenTheLauncherClosedMeanwhile() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let onClose = try #require(parts.window.onClose)
        onClose(application)
        parts.launcher.isOpen = false
        parts.coordinator.launcherDidClose()
        parts.pendingThen.forEach { $0() }
        #expect(parts.launcher.takeTypingAgainCount == 0)
    }

    @Test func launcherClosingCancelsAPendingRefocus() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let onClose = try #require(parts.window.onClose)
        onClose(application)
        #expect(parts.cancelCount == 0)
        parts.coordinator.launcherDidClose()
        #expect(parts.cancelCount == 1)
    }

    @Test func launcherClosingTurnsSettingsIntoAnOrdinaryWindow() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.launcherDidClose()
        #expect(!parts.window.isFloatingAboveLauncher)
        #expect(parts.window.isHandingFocusBackOnClose)
        #expect(!parts.launcher.isHeldOpen)
        #expect(parts.window.closeCount == 0)
    }

    @Test func outsideClickWhileHeldClosesSettingsToo() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        // The presenter reports the launcher closed before it reports the outside click.
        parts.coordinator.launcherDidClose()
        parts.coordinator.launcherClosedByOutsideClick()
        #expect(parts.window.closeCount == 1)
    }

    @Test func outsideClickWhileHeldClosesSettingsWithoutHandingFocusBack() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.launcher.isOpen = false
        parts.coordinator.launcherDidClose()
        parts.coordinator.launcherClosedByOutsideClick()
        #expect(parts.window.closeCount == 1)
        #expect(parts.window.wasHandingFocusBackWhenClosed == false)
        #expect(parts.log.events.isEmpty)
        #expect(parts.launcher.takeTypingAgainCount == 0)
        #expect(parts.window.isHandingFocusBackOnClose)
    }

    @Test func outsideClickOnALaterSummonLeavesOrdinarySettingsOpen() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.launcherDidClose()
        // A later summon without the gear, then an outside click closes the launcher again.
        parts.coordinator.launcherDidClose()
        parts.coordinator.launcherClosedByOutsideClick()
        #expect(parts.window.closeCount == 0)
    }

    @Test func outsideClickWithMenuOpenedSettingsLeavesItOpen() {
        let parts = Parts()
        parts.window.isVisible = true
        parts.coordinator.launcherDidClose()
        parts.coordinator.launcherClosedByOutsideClick()
        #expect(parts.window.closeCount == 0)
    }

    @Test func shortcutIsIgnoredWhileSettingsRecords() {
        let parts = Parts()
        parts.window.isVisible = true
        parts.window.isRecording = true
        #expect(parts.coordinator.isShortcutIgnored)
        parts.window.isRecording = false
        #expect(!parts.coordinator.isShortcutIgnored)
        parts.window.isVisible = false
        parts.window.isRecording = true
        #expect(!parts.coordinator.isShortcutIgnored)
    }

    // MARK: Two companions

    @Test func twoCompanionsHoldTheLauncherUntilBothClose() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        let closeSettings = try #require(parts.window.onClose)
        closeSettings(application)
        #expect(parts.log.events.isEmpty)
        #expect(parts.launcher.isHeldOpen)
        #expect(parts.helpWindow.isFloatingAboveLauncher)
        let closeHelp = try #require(parts.helpWindow.onClose)
        closeHelp(application)
        #expect(parts.log.events == ["handFocusBack"])
        parts.pendingThen.forEach { $0() }
        #expect(parts.log.events == ["handFocusBack", "takeTypingAgain"])
        #expect(!parts.launcher.isHeldOpen)
    }

    @Test func theLastCloseHandsBackToTheAppSavedByTheFirst() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        let closeSettings = try #require(parts.window.onClose)
        closeSettings(application)
        let closeHelp = try #require(parts.helpWindow.onClose)
        closeHelp(nil)
        #expect(parts.handedBackTo.count == 1)
        #expect(parts.handedBackTo.first == application)
    }

    @Test func outsideClickClosesEveryCompanionOpenedFromTheLauncher() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        parts.launcher.isOpen = false
        parts.coordinator.launcherDidClose()
        parts.coordinator.launcherClosedByOutsideClick()
        #expect(parts.window.closeCount == 1)
        #expect(parts.helpWindow.closeCount == 1)
        #expect(parts.window.wasHandingFocusBackWhenClosed == false)
        #expect(parts.helpWindow.wasHandingFocusBackWhenClosed == false)
        #expect(parts.log.events.isEmpty)
        #expect(parts.window.isHandingFocusBackOnClose)
        #expect(parts.helpWindow.isHandingFocusBackOnClose)
    }

    @Test func launcherClosingTurnsEveryCompanionIntoAnOrdinaryWindow() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        parts.coordinator.launcherDidClose()
        for window in [parts.window, parts.helpWindow] {
            #expect(!window.isFloatingAboveLauncher)
            #expect(window.isHandingFocusBackOnClose)
            #expect(window.closeCount == 0)
        }
        #expect(!parts.launcher.isHeldOpen)
    }

    @Test func openingACompanionCancelsAPendingRefocus() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let closeSettings = try #require(parts.window.onClose)
        closeSettings(application)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        #expect(parts.cancelCount == 1)
        #expect(parts.launcher.isHeldOpen)
    }

    @Test func closingAMenuOpenedCompanionKeepsAPendingRefocus() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let closeSettings = try #require(parts.window.onClose)
        closeSettings(application)
        parts.helpWindow.isVisible = true
        let closeHelp = try #require(parts.helpWindow.onClose)
        closeHelp(application)
        #expect(parts.cancelCount == 0)
        parts.pendingThen.forEach { $0() }
        #expect(parts.launcher.takeTypingAgainCount == 1)
    }

    @Test func helpNeverBlocksTheShortcut() {
        let parts = Parts()
        parts.helpWindow.isVisible = true
        parts.helpWindow.isRecording = false
        #expect(!parts.coordinator.isShortcutIgnored)
    }

    // MARK: Follow-ups

    @Test func aMenuOpenedCompanionFloatsWhileTheLauncherIsHeld() {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.showFromMenu(parts.helpWindow)
        #expect(parts.helpWindow.isFloatingAboveLauncher)
        #expect(parts.helpWindow.isHandingFocusBackOnClose)
        #expect(parts.helpWindow.showCount == 1)
    }

    @Test func aMenuOpenedCompanionDoesNotFloatWithoutAHold() {
        let parts = Parts()
        parts.coordinator.showFromMenu(parts.helpWindow)
        #expect(!parts.helpWindow.isFloatingAboveLauncher)
        #expect(parts.helpWindow.showCount == 1)
    }

    @Test func openingACompanionDuringAHandBackKeepsItsTarget() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        let windowClose = try #require(parts.window.onClose)
        windowClose(application)
        parts.coordinator.openFromLauncher(parts.helpWindow)
        let helpWindowClose = try #require(parts.helpWindow.onClose)
        helpWindowClose(nil)
        #expect(parts.handedBackTo.count == 2)
        #expect(parts.handedBackTo.last == application)
    }

    @Test func closingAMenuOpenedCompanionKeepsTheHoldOfAnother() throws {
        let parts = Parts()
        parts.coordinator.openFromLauncher(parts.window)
        parts.coordinator.showFromMenu(parts.helpWindow)
        let helpWindowClose = try #require(parts.helpWindow.onClose)
        helpWindowClose(application)
        #expect(parts.log.events.isEmpty)
        #expect(parts.launcher.isHeldOpen)
        #expect(!parts.helpWindow.isFloatingAboveLauncher)
        let windowClose = try #require(parts.window.onClose)
        windowClose(application)
        #expect(parts.log.events == ["handFocusBack"])
        parts.pendingThen.forEach { $0() }
        #expect(parts.log.events == ["handFocusBack", "takeTypingAgain"])
    }
}

// How to Use's About button: `replace(_:with:)`.
extension LauncherCompanionCoordinatorTests {
    private func partsWithNamedWindows() -> Parts {
        let parts = Parts()
        parts.helpWindow.name = "help"
        parts.helpWindow.eventLog = parts.log
        parts.aboutWindow.name = "about"
        parts.aboutWindow.eventLog = parts.log
        return parts
    }

    @Test func aboutFromLauncherHelpOpensAboutBeforeClosingHelpAndKeepsTheHold() {
        let parts = partsWithNamedWindows()
        parts.coordinator.openFromLauncher(parts.helpWindow)
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.log.events == ["show help", "show about", "close help"])
        #expect(parts.launcher.isHeldOpen)
        #expect(parts.aboutWindow.isFloatingAboveLauncher)
        #expect(!parts.aboutWindow.isHandingFocusBackOnClose)
        #expect(parts.helpWindow.wasHandingFocusBackWhenClosed == false)
        #expect(parts.handedBackTo.isEmpty)
    }

    @Test func closingAboutAfterLauncherHelpHandsBackToHelpsAppThenRefocusesTheLauncher() throws {
        let parts = partsWithNamedWindows()
        parts.coordinator.openFromLauncher(parts.helpWindow)
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        let closeAbout = try #require(parts.aboutWindow.onClose)
        closeAbout(nil)
        #expect(parts.handedBackTo.count == 1)
        #expect(parts.handedBackTo.first == application)
        try #require(parts.pendingThen.count == 1)
        parts.pendingThen[0]()
        #expect(!parts.launcher.isHeldOpen)
        #expect(parts.launcher.takeTypingAgainCount == 1)
    }

    @Test func aboutFromMenuHelpTakesOverHelpsAppAndHelpClosesWithoutHandingBack() {
        let parts = partsWithNamedWindows()
        parts.launcher.isOpen = false
        parts.helpWindow.isVisible = true
        parts.helpWindow.previousApplication = application
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.log.events == ["show about", "close help"])
        #expect(parts.aboutWindow.takenOverApplications == [application])
        #expect(parts.helpWindow.wasHandingFocusBackWhenClosed == false)
        #expect(parts.helpWindow.isHandingFocusBackOnClose)
        #expect(!parts.aboutWindow.isFloatingAboveLauncher)
        #expect(!parts.launcher.isHeldOpen)
        #expect(parts.handedBackTo.isEmpty)
    }

    @Test func aboutFromMenuHelpFloatsWhileTheLauncherIsHeld() {
        let parts = partsWithNamedWindows()
        parts.coordinator.openFromLauncher(parts.window)
        parts.helpWindow.isVisible = true
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.aboutWindow.isFloatingAboveLauncher)
    }

    @Test func aboutThatFailsToAppearFromLauncherHelpLeavesHelpOpenAndDropsAboutFromTheHold() throws {
        let parts = partsWithNamedWindows()
        parts.coordinator.openFromLauncher(parts.helpWindow)
        parts.aboutWindow.isFailingToShow = true
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.helpWindow.closeCount == 0)
        #expect(parts.launcher.isHeldOpen)
        #expect(!parts.aboutWindow.isFloatingAboveLauncher)
        #expect(parts.aboutWindow.isHandingFocusBackOnClose)
        // Help is now the only window holding the launcher: closing it hands focus back.
        let closeHelp = try #require(parts.helpWindow.onClose)
        closeHelp(application)
        #expect(parts.handedBackTo.count == 1)
    }

    @Test func aboutThatFailsToAppearFromMenuHelpLeavesHelpOpen() {
        let parts = partsWithNamedWindows()
        parts.helpWindow.isVisible = true
        parts.aboutWindow.isFailingToShow = true
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.helpWindow.closeCount == 0)
        #expect(parts.helpWindow.isHandingFocusBackOnClose)
    }

    @Test func aboutAlreadyHeldForTheLauncherKeepsItsAppWhenMenuHelpSwapsToIt() {
        let parts = partsWithNamedWindows()
        parts.coordinator.openFromLauncher(parts.aboutWindow)
        parts.helpWindow.isVisible = true
        parts.helpWindow.previousApplication = application
        parts.coordinator.replace(parts.helpWindow, with: parts.aboutWindow)
        #expect(parts.aboutWindow.takenOverApplications.isEmpty)
        #expect(parts.aboutWindow.showCount == 2)
        #expect(parts.helpWindow.closeCount == 1)
    }
}
