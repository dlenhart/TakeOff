import Foundation

/// An exclusive advisory lock on one file, held until this object is released or the process ends.
///
/// macOS drops the lock when the process exits, even after a crash, so a lock is never left behind.
final class InstanceLock {
    private let fileURL: URL
    private var fileDescriptor: Int32?

    /// Creates an unlocked lock on `fileURL`; the file and its folder are created when it is acquired.
    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    deinit {
        guard let fileDescriptor else { return }
        // Closing the file releases the lock; there is nothing to report while being released.
        close(fileDescriptor)
    }

    /// Takes the lock; returns false when another holder has it. Throws when the file cannot be created or locked.
    ///
    /// Acquiring a lock this object already holds returns true.
    func acquire() throws -> Bool {
        if fileDescriptor != nil { return true }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let openedDescriptor = open(fileURL.path(percentEncoded: false), O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard openedDescriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard flock(openedDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            let lockError = errno
            close(openedDescriptor)
            if lockError == EWOULDBLOCK { return false }
            throw POSIXError(POSIXErrorCode(rawValue: lockError) ?? .EIO)
        }
        fileDescriptor = openedDescriptor
        return true
    }
}
