import Foundation
import TakeOffCore

/// Stores launch history as `launch-history.json` in one directory. It is the only writer of that file.
///
/// The user's saved history is never overwritten or lost by accident: a file that cannot be used is
/// renamed aside rather than replaced, a file from a newer version is left alone, and writes are atomic.
@MainActor
final class JsonLaunchHistoryRepository: LaunchHistoryRepository {
    private static let fileName = "launch-history.json"
    private static let maximumSetAsideAttempts = 1_000

    private let directory: URL
    private let dateProvider: any DateProvider
    private let fileManager = FileManager.default

    private var fileURL: URL { directory.appending(path: Self.fileName, directoryHint: .notDirectory) }

    /// Creates a repository for `directory`; `dateProvider` only names set-aside files.
    init(directory: URL, dateProvider: any DateProvider = SystemDateProvider()) {
        self.directory = directory
        self.dateProvider = dateProvider
    }

    /// Reads the history. A missing file is an empty history.
    ///
    /// Throws `fromNewerVersion` for a newer file, leaving it in place. Throws `unreadable(movedTo:)`
    /// when the bytes are invalid (the file is renamed aside first) or cannot be read at all (`movedTo`
    /// is nil and the file stays, since its contents may be fine).
    func load() throws -> LaunchHistory {
        // Links are refused, never followed: the target is not ours to read, and a later save would replace the link.
        let isLink: Bool
        do {
            isLink = try isSymbolicLinkAtHistoryPath()
        } catch {
            throw HistoryError.unreadable(movedTo: nil)
        }
        if isLink { throw HistoryError.unreadable(movedTo: nil) }

        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return LaunchHistory()
        } catch {
            throw HistoryError.unreadable(movedTo: nil)
        }

        let decoder = JSONDecoder()
        let version: Int
        do {
            version = try decoder.decode(LaunchHistoryVersionProbe.self, from: data).version
        } catch {
            throw try setAsideInvalidFile()
        }
        if version > LaunchHistoryDocument.currentVersion { throw HistoryError.fromNewerVersion(version) }
        guard version == LaunchHistoryDocument.currentVersion else { throw try setAsideInvalidFile() }

        do {
            return try history(from: decoder.decode(LaunchHistoryDocument.self, from: data))
        } catch {
            throw try setAsideInvalidFile()
        }
    }

    /// Replaces the stored history atomically, so the previous file survives any failure.
    ///
    /// Throws `unwritable` with a readable reason; equal histories produce identical bytes.
    /// A symbolic link at the history path is refused, leaving the link and its target untouched.
    func save(_ history: LaunchHistory) throws {
        do {
            if try isSymbolicLinkAtHistoryPath() {
                throw HistoryError.unwritable(reason: "\(Self.fileName) is a symbolic link; TakeOff does not replace links.")
            }
            let data = try encodedData(for: history)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        } catch let error as HistoryError {
            throw error
        } catch let error as HistoryDateTextError {
            throw HistoryError.unwritable(reason: "A launch day is outside the supported years 0001 to 9999 (\(error)).")
        } catch {
            throw HistoryError.unwritable(reason: error.localizedDescription)
        }
    }

    /// Whether the history path is a link, checked without following it (lstat semantics).
    /// Nothing there is not a link; any other failure to look (for example an unreadable parent) propagates.
    private func isSymbolicLinkAtHistoryPath() throws -> Bool {
        do {
            let attributes = try fileManager.attributesOfItem(atPath: fileURL.path(percentEncoded: false))
            return attributes[.type] as? FileAttributeType == .typeSymbolicLink
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return false
        }
    }

    private func history(from document: LaunchHistoryDocument) throws -> LaunchHistory {
        var result = LaunchHistory()
        var seenIdentities: Set<ApplicationIdentity> = []
        for record in document.applications {
            guard !record.bundleIdentifier.isEmpty, !record.path.isEmpty else { throw InvalidHistoryError.emptyIdentity }
            let identity = ApplicationIdentity(bundleIdentifier: record.bundleIdentifier, path: record.path)
            guard seenIdentities.insert(identity).inserted else { throw InvalidHistoryError.repeatedApplication }
            for (dayText, count) in record.launches {
                guard let day = HistoryDateText.day(from: dayText) else { throw InvalidHistoryError.invalidDate }
                try result.add(count, for: identity, on: day)
            }
        }
        return result
    }

    private func encodedData(for history: LaunchHistory) throws -> Data {
        let records = try history.identities
            .sorted { ($0.bundleIdentifier, $0.path) < ($1.bundleIdentifier, $1.path) }
            .compactMap { identity -> LaunchHistoryDocument.ApplicationRecord? in
                let counts = history.counts(for: identity)
                if counts.isEmpty { return nil }
                var launches: [String: Int] = [:]
                for (day, count) in counts { launches[try HistoryDateText.text(for: day)] = count }
                return .init(bundleIdentifier: identity.bundleIdentifier, path: identity.path, launches: launches)
            }
        let encoder = JSONEncoder()
        // Sorted keys keep equal histories byte-identical; slashes stay readable in paths.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(LaunchHistoryDocument(version: LaunchHistoryDocument.currentVersion, applications: records))
    }

    /// Renames the history file to a name that is not in use and returns the error to throw.
    ///
    /// `moveItem` never replaces an existing item (verified, including a dangling link at the destination:
    /// it fails with "file exists"), so a collision is detected by the rename itself and earlier
    /// set-asides survive. There is deliberately no separate existence pre-check, which would add a
    /// second path that only a race could reach.
    /// If no rename succeeds the original stays in place and `movedTo` is nil.
    private func setAsideInvalidFile() throws -> HistoryError {
        let timestamp: String
        do {
            timestamp = try HistoryDateText.timestamp(for: dateProvider.currentDate)
        } catch {
            // Safe: without a timestamp nothing is renamed, so the original stays in place, which is
            // exactly what `movedTo: nil` tells the caller.
            return .unreadable(movedTo: nil)
        }
        for attempt in 1...Self.maximumSetAsideAttempts {
            let suffix = attempt == 1 ? "" : "-\(attempt)"
            let candidate = directory.appending(
                path: "launch-history.unreadable-\(timestamp)\(suffix).json", directoryHint: .notDirectory)
            do {
                try fileManager.moveItem(at: fileURL, to: candidate)
                return .unreadable(movedTo: candidate.path(percentEncoded: false))
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            } catch {
                return .unreadable(movedTo: nil)
            }
        }
        return .unreadable(movedTo: nil)
    }
}

/// Why bytes that decoded as JSON are still not a usable history.
private enum InvalidHistoryError: Error {
    case emptyIdentity
    case repeatedApplication
    case invalidDate
}
