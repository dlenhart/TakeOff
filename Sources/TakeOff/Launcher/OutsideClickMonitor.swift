import AppKit

/// Reports clicks that land outside TakeOff, only while the panel is open.
@MainActor
final class OutsideClickMonitor {
    private let install: (@escaping () -> Void) -> Void
    private let remove: () -> Void
    private var isRunning = false

    /// Creates a monitor; `install` starts watching with the given click handler and `remove` stops watching.
    init(install: @escaping (@escaping () -> Void) -> Void, remove: @escaping () -> Void) {
        self.install = install
        self.remove = remove
    }

    /// Creates a monitor that watches mouse-down events of other apps, which needs no privacy permission.
    convenience init(problems: ProblemReporter) {
        var eventMonitor: Any?
        self.init(
            install: { onClick in
                eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
                    let ownWindowNumbers = NSApplication.shared.windows.filter(\.isVisible).map(\.windowNumber)
                    guard !Self.isClickOnOwnWindow(clickedWindowNumber: event.windowNumber, ownWindowNumbers: ownWindowNumbers) else { return }
                    onClick()
                }
                guard eventMonitor == nil else { return }
                problems.report(
                    .internalFault,
                    message: "TakeOff could not watch for clicks outside its panel. Press Esc to close the panel, and reopen TakeOff.",
                    isAlert: true)
            },
            remove: {
                guard let installedMonitor = eventMonitor else { return }
                NSEvent.removeMonitor(installedMonitor)
                eventMonitor = nil
            })
    }

    /// Whether a click the global monitor reported landed on one of TakeOff's own windows.
    ///
    /// The global monitor is meant to see only other apps' clicks, but while TakeOff is not the active app, the click
    /// that activates it, such as the first click into Settings floating above the launcher, is reported too (seen
    /// in a log, 2026-12-06: the "outside" click hit the Settings window). Such a click is not outside TakeOff.
    nonisolated static func isClickOnOwnWindow(clickedWindowNumber: Int, ownWindowNumbers: [Int]) -> Bool {
        // Zero means the event names no window: the click was on the desktop or another app's area.
        clickedWindowNumber != 0 && ownWindowNumbers.contains(clickedWindowNumber)
    }

    /// Starts watching; must be stopped before it is started again.
    func start(onClick: @escaping () -> Void) {
        precondition(!isRunning, "OutsideClickMonitor is already running")
        isRunning = true
        install(onClick)
    }

    /// Stops watching; stopping when not running does nothing.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        remove()
    }
}
