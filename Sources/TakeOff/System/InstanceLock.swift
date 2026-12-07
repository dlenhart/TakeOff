import Foundation

/// An exclusive file lock, held until released or the process exits (even by crashing), so it's never left stale.
final class InstanceLock {
    private let fileURL: URL
    private var fileDescriptor: Int32?

    /// The file and folder are created on `acquire`.
    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    deinit {
        guard let fileDescriptor else { return }
        // Closing releases the lock.
        close(fileDescriptor)
    }

    /// Takes the lock; false if someone else holds it. Throws if the file can't be created or locked.
    func acquire() throws -> Bool {
        if fileDescriptor != nil { return true }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // O_NOFOLLOW: a link planted at the lock path would make us open (and lock) its target instead.
        let openedDescriptor = open(fileURL.path(percentEncoded: false), O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard openedDescriptor >= 0 else { throw POSIXError.fromCode() }
        guard flock(openedDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            let lockError = errno
            close(openedDescriptor)
            if lockError == EWOULDBLOCK { return false }
            throw POSIXError.fromCode(lockError)
        }
        fileDescriptor = openedDescriptor
        return true
    }
}
