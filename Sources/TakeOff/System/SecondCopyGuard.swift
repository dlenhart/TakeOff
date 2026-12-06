import Foundation

/// Detects another running copy, which would overwrite the history. Uses a file lock beside the history, so it
/// covers `swift run` and TakeOff.app alike.
@MainActor
final class SecondCopyGuard {
    private let lock: InstanceLock

    /// Creates the guard.
    init(lock: InstanceLock) {
        self.lock = lock
    }

    /// Puts the lock in `dataFolder`.
    convenience init(dataFolder: URL) {
        self.init(lock: InstanceLock(fileURL: dataFolder.appending(path: AppConstants.Files.lock, directoryHint: .notDirectory)))
    }

    /// Takes the lock for this process; true if another copy holds it. Throws if the lock file fails.
    func isAnotherCopyRunning() throws -> Bool {
        try !lock.acquire()
    }
}
