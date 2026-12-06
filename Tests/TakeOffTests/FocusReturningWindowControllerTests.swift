import AppKit
import Testing
@testable import TakeOff

@MainActor
struct FocusReturningWindowControllerTests {
    @MainActor
    private final class RecordingWindowController: FocusReturningWindowController {
        var events: [String] = []
        override func prepareToClose() { events.append("prepareToClose") }
    }

    private func makeController() -> RecordingWindowController {
        RecordingWindowController(problems: ProblemReporter(presentAlert: { _ in }))
    }

    @Test func isNotVisibleAndDoesNothingOnCloseBeforeTheWindowIsMade() {
        let controller = makeController()
        #expect(!controller.isVisible)
        controller.close()
        #expect(!controller.isVisible)
    }

    @Test func windowWillCloseRunsPrepareToCloseThenOnCloseEvenWhenNotHandingFocusBack() {
        let controller = makeController()
        controller.handsFocusBackOnClose = false
        var previousApplications: [NSRunningApplication?] = []
        controller.onClose = { [unowned controller] application in
            controller.events.append("onClose")
            previousApplications.append(application)
            // The owner resetting the flag here must not turn into a hand-back; headless, only that it does not crash.
            controller.handsFocusBackOnClose = true
        }
        controller.windowWillClose(Notification(name: NSWindow.willCloseNotification))
        #expect(controller.events == ["prepareToClose", "onClose"])
        #expect(previousApplications.count == 1)
    }
}

@MainActor
struct FocusHandbackAwaitingDeactivationTests {
    @Test func withNoApplicationThenRunsAtOnce() {
        var didRun = false
        _ = LauncherCompanionCoordinator.handFocusBackAndAwaitDeactivation(nil) { didRun = true }
        #expect(didRun)
    }

    @Test func withTheCurrentApplicationThenRunsAtOnce() {
        var didRun = false
        _ = LauncherCompanionCoordinator.handFocusBackAndAwaitDeactivation(NSRunningApplication.current) { didRun = true }
        #expect(didRun)
    }
}
