import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

/// A clock frozen at 2026-11-30T12:34:56Z, so set-aside file names are predictable.
struct FixedDateProvider: DateProvider {
    let currentDate: Date

    static let november30th2026 = FixedDateProvider(currentDate: Date(timeIntervalSince1970: 1_796_042_096))
    static let expectedTimestamp = "20261130T123456Z"
}

/// A unique temporary directory for one test, removed afterwards even if permissions were changed.
final class TemporaryDirectory: Sendable {
    let url: URL

    init() throws {
        let base = FileManager.default.temporaryDirectory
        url = base.appending(path: "takeoff-history-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    var historyFileURL: URL { url.appending(path: "launch-history.json", directoryHint: .notDirectory) }

    func setAsideFileURL(suffix: String = "") -> URL {
        url.appending(
            path: "launch-history.unreadable-\(FixedDateProvider.expectedTimestamp)\(suffix).json",
            directoryHint: .notDirectory)
    }

    func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false)).sorted()
    }

    func write(_ text: String, to fileURL: URL) throws {
        try Data(text.utf8).write(to: fileURL)
    }

    func setPermissions(_ permissions: Int, of target: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path(percentEncoded: false))
    }

    /// Restores access to everything under the directory, then deletes it.
    func remove() {
        let fileManager = FileManager.default
        let paths = (fileManager.enumerator(atPath: url.path(percentEncoded: false))?.allObjects as? [String]) ?? []
        for relativePath in [""] + paths {
            let full = relativePath.isEmpty ? url : url.appending(path: relativePath)
            try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: full.path(percentEncoded: false))
        }
        try? fileManager.removeItem(at: url)
    }
}
