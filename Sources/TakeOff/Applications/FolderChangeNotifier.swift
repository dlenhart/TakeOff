import CoreServices
import Foundation

/// Raised when file system notifications cannot be set up.
enum FolderChangeNotifierError: Error, Equatable {
    case streamCreationFailed
    case streamStartFailed
}

/// Tells the app that something changed under the watched folders, using FSEvents.
///
/// The system coalesces changes for `latency` seconds, so installing an app reports once, not once per
/// file. Nothing runs while the folders are quiet: there are no timers and no polling.
@MainActor
final class FolderChangeNotifier {
    /// Holds the callback for the C stream; the stream retains it and releases it when the stream is released.
    private final class CallbackBox: Sendable {
        let onChange: @MainActor () -> Void
        init(onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }
    }

    private let rootPaths: [String]
    private let latency: TimeInterval
    private var stream: FSEventStreamRef?

    /// Creates a notifier for `roots`. `latency` is how long the system gathers changes before reporting.
    init(roots: [URL], latency: TimeInterval = 2) {
        self.rootPaths = roots.map { $0.path(percentEncoded: false) }
        self.latency = latency
    }

    isolated deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// Starts watching; `onChange` runs on the main actor, after each batch of changes.
    ///
    /// Throws when the stream cannot be created or started. Starting twice is a programming error.
    func start(onChange: @escaping @MainActor () -> Void) throws {
        precondition(stream == nil, "FolderChangeNotifier.start was called twice")

        let box = CallbackBox(onChange: onChange)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(box).toOpaque(),
            retain: Self.retainCallbackBox, release: Self.releaseCallbackBox, copyDescription: nil)

        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot)
        guard let createdStream = FSEventStreamCreate(
            nil, Self.deliverChanges, &context, rootPaths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
        else { throw FolderChangeNotifierError.streamCreationFailed }

        FSEventStreamSetDispatchQueue(createdStream, DispatchQueue.main)
        guard FSEventStreamStart(createdStream) else {
            FSEventStreamInvalidate(createdStream)
            FSEventStreamRelease(createdStream)
            throw FolderChangeNotifierError.streamStartFailed
        }
        stream = createdStream
    }

    // The stream calls these from C on its own schedule, so they are not part of the main actor's state.

    private nonisolated static let retainCallbackBox: @convention(c) (UnsafeRawPointer?) -> UnsafeRawPointer? = { info in
        guard let info else { return nil }
        _ = Unmanaged<CallbackBox>.fromOpaque(info).retain()
        return info
    }

    private nonisolated static let releaseCallbackBox: @convention(c) (UnsafeRawPointer?) -> Void = { info in
        guard let info else { return }
        Unmanaged<CallbackBox>.fromOpaque(info).release()
    }

    private nonisolated static let deliverChanges: FSEventStreamCallback = { _, info, _, _, _, _ in
        guard let info else { return }
        let box = Unmanaged<CallbackBox>.fromOpaque(info).takeUnretainedValue()
        // The stream is scheduled on the main queue, so this is already the main actor's thread.
        MainActor.assumeIsolated { box.onChange() }
    }
}
