import Foundation

/// Tells whether another copy of TakeOff is running, because two copies would overwrite each other's history.
///
/// Decided by the kernel lock on a file beside the history alone (R45): it covers every way of running TakeOff,
/// `swift run` and TakeOff.app alike and mixed, since they all share that one history.
@MainActor
final class SecondCopyGuard {
    /// The lock file's name inside TakeOff's data folder, beside the history.
    static let lockFileName = "TakeOff.lock"

    private let lock: InstanceLock

    /// Creates a guard over `lock`.
    init(lock: InstanceLock) {
        self.lock = lock
    }

    /// Creates a guard with its lock in `dataFolder`.
    convenience init(dataFolder: URL) {
        self.init(lock: InstanceLock(fileURL: dataFolder.appending(path: Self.lockFileName, directoryHint: .notDirectory)))
    }

    /// Takes the lock for the life of this process and reports whether another copy holds it.
    ///
    /// Throws when the lock file cannot be created or locked.
    func isAnotherCopyRunning() throws -> Bool {
        try !lock.acquire()
    }
}
