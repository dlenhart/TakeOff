import Dispatch

/// Calls `onPressure` on the main thread when macOS reports memory pressure (warning or critical).
@MainActor
final class MemoryPressureMonitor {
    private let source: DispatchSourceMemoryPressure

    /// Starts watching at once.
    init(onPressure: @escaping @MainActor () -> Void) {
        source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated { onPressure() }
        }
        source.activate()
    }

    isolated deinit {
        source.cancel()
    }
}
