import Testing
@testable import TakeOff

@MainActor
struct OutsideClickMonitorTests {
    private final class Recorder {
        var events: [String] = []
        var onClick: (() -> Void)?
    }

    @Test func watchesOnlyBetweenStartAndStop() {
        let recorder = Recorder()
        let monitor = OutsideClickMonitor(
            install: { onClick in
                recorder.events.append("install")
                recorder.onClick = onClick
            },
            remove: { recorder.events.append("remove") })
        #expect(recorder.events.isEmpty)
        monitor.start { recorder.events.append("click") }
        recorder.onClick?()
        monitor.stop()
        monitor.stop()
        monitor.start {}
        #expect(recorder.events == ["install", "click", "remove", "install"])
    }

    @Test func stoppingBeforeStartingRemovesNothing() {
        let recorder = Recorder()
        OutsideClickMonitor(install: { _ in }, remove: { recorder.events.append("remove") }).stop()
        #expect(recorder.events.isEmpty)
    }

    @Test func aClickOnOneOfTakeOffsOwnWindowsIsNotOutside() {
        #expect(OutsideClickMonitor.isClickOnOwnWindow(clickedWindowNumber: 802, ownWindowNumbers: [793, 802]))
    }

    @Test func aClickOnAnotherAppsWindowOrNoWindowIsOutside() {
        #expect(!OutsideClickMonitor.isClickOnOwnWindow(clickedWindowNumber: 455, ownWindowNumbers: [793, 802]))
        #expect(!OutsideClickMonitor.isClickOnOwnWindow(clickedWindowNumber: 0, ownWindowNumbers: [0, 793]))
        #expect(!OutsideClickMonitor.isClickOnOwnWindow(clickedWindowNumber: 802, ownWindowNumbers: []))
    }
}
