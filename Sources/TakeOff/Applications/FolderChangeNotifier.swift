import CoreServices
import Foundation

/// Thrown when file system notifications can't be set up.
enum FolderChangeNotifierError: Error, Equatable {
    case streamCreationFailed
    case streamStartFailed
}

/// Reports changes under the watched folders, using FSEvents. Changes are batched for `latency` seconds, so an
/// install reports once; quiet folders cost nothing.
@MainActor
final class FolderChangeNotifier {
    /// The callback, handed to the C stream, which retains it.
    private final class CallbackBox: Sendable {
        let onChange: @MainActor () -> Void
        init(onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }
    }

    private let rootPaths: [String]
    private let latency: TimeInterval
    private var stream: FSEventStreamRef?

    /// `latency` is how long changes are batched before reporting.
    init(roots: [URL], latency: TimeInterval = Timing.folderChangeBatchingSeconds) {
        self.rootPaths = roots.map { $0.path(percentEncoded: false) }
        self.latency = latency
    }

    isolated deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// Starts watching; `onChange` runs on the main actor after each batch. Throws if the stream fails.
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

    // Called from C by the stream, so they're nonisolated.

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
        // The stream runs on the main queue.
        MainActor.assumeIsolated { box.onChange() }
    }
}
