import Foundation

/// Thin wrappers over `stat` that tell "nothing there" apart from real failures.
enum FileStatus {
    /// What `stat` reports for `path`, following links; nil when nothing is there. Other failures throw.
    static func information(atPath path: String) throws -> stat? {
        var information = stat()
        if stat(path, &information) == 0 { return information }
        let code = errno
        if code == ENOENT || code == ENOTDIR { return nil }
        throw POSIXError.fromCode(code)
    }

    /// Whether something exists at `path`, following links. Throws for anything other than "not there".
    static func isPresent(atPath path: String) throws -> Bool {
        try information(atPath: path) != nil
    }
}

extension POSIXError {
    /// The error for a C error code, by default the current `errno`; EIO for an unknown code.
    static func fromCode(_ code: Int32 = errno) -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }
}
