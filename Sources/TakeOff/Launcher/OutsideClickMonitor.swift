import AppKit

/// Reports clicks outside TakeOff while the panel is open.
@MainActor
final class OutsideClickMonitor {
    private let install: (@escaping () -> Void) -> Void
    private let remove: () -> Void
    private var isRunning = false

    /// `install` starts watching with the click handler; `remove` stops.
    init(install: @escaping (@escaping () -> Void) -> Void, remove: @escaping () -> Void) {
        self.install = install
        self.remove = remove
    }

    /// Watches other apps' mouse-downs, which needs no permission.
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
                problems.report(.internalFault, message: UserText.Launcher.outsideClickWatchFailed, isAlert: true)
            },
            remove: {
                guard let installedMonitor = eventMonitor else { return }
                NSEvent.removeMonitor(installedMonitor)
                eventMonitor = nil
            })
    }

    /// Whether a reported click hit one of TakeOff's own windows.
    /// While TakeOff is inactive, the global monitor also reports the click that activates it, such as the first
    /// click into Settings. That click isn't outside.
    nonisolated static func isClickOnOwnWindow(clickedWindowNumber: Int, ownWindowNumbers: [Int]) -> Bool {
        // 0 means no window: the desktop or another app.
        clickedWindowNumber != 0 && ownWindowNumbers.contains(clickedWindowNumber)
    }

    /// Starts watching; stop before starting again.
    func start(onClick: @escaping () -> Void) {
        precondition(!isRunning, "OutsideClickMonitor is already running")
        isRunning = true
        install(onClick)
    }

    /// Stops watching.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        remove()
    }
}
