import Foundation
import TakeOffCore

/// Stores launch history in `launch-history.json`; the only writer of that file.
/// Never loses data: a bad file is renamed aside, a newer version's file is left alone, writes are atomic.
@MainActor
final class JsonLaunchHistoryRepository: LaunchHistoryRepository {
    private static let maximumSetAsideAttempts = 1_000

    private let directory: URL
    private let dateProvider: any DateProvider
    private let fileManager = FileManager.default

    private var fileURL: URL { directory.appending(path: AppConstants.Files.history, directoryHint: .notDirectory) }

    /// `dateProvider` is only used to name set-aside files.
    init(directory: URL, dateProvider: any DateProvider = SystemDateProvider()) {
        self.directory = directory
        self.dateProvider = dateProvider
    }

    /// Reads the history; a missing file is empty history.
    /// Throws `fromNewerVersion` (file left alone), or `unreadable` with where a bad file was moved, or nil if
    /// it couldn't be read at all and was left in place.
    func load() throws -> LaunchHistory {
        try refuseLinkAtHistoryPath()
        guard let data = try readHistoryData() else { return LaunchHistory() }
        try checkVersion(of: data)
        return try decodeHistory(from: data)
    }

    /// Replaces the file atomically. Throws `unwritable`, including for a link at the history path.
    /// Equal histories produce identical bytes.
    func save(_ history: LaunchHistory) throws {
        do {
            if try isSymbolicLinkAtHistoryPath() {
                throw HistoryError.unwritable(reason: UserText.History.historyIsLink(AppConstants.Files.history))
            }
            let data = try encodedData(for: history)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        } catch let error as HistoryError {
            throw error
        } catch let error as HistoryDateTextError {
            throw HistoryError.unwritable(reason: UserText.History.dayOutOfRange(error))
        } catch {
            throw HistoryError.unwritable(reason: error.localizedDescription)
        }
    }

    /// Refuses links, since the target isn't ours and saving would replace the link. A failed check refuses too.
    private func refuseLinkAtHistoryPath() throws {
        guard (try? isSymbolicLinkAtHistoryPath()) == false else { throw HistoryError.unreadable(movedTo: nil) }
    }

    /// The file's bytes, or nil when there's no file. A file that can't be read is left in place.
    private func readHistoryData() throws -> Data? {
        do {
            return try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            throw HistoryError.unreadable(movedTo: nil)
        }
    }

    /// Leaves a newer version's file alone; sets aside anything else that isn't the current version.
    private func checkVersion(of data: Data) throws {
        let version: Int
        do {
            version = try JSONDecoder().decode(LaunchHistoryVersionProbe.self, from: data).version
        } catch {
            throw try setAsideInvalidFile()
        }
        if version > LaunchHistoryDocument.currentVersion { throw HistoryError.fromNewerVersion(version) }
        guard version == LaunchHistoryDocument.currentVersion else { throw try setAsideInvalidFile() }
    }

    private func decodeHistory(from data: Data) throws -> LaunchHistory {
        do {
            return try history(from: JSONDecoder().decode(LaunchHistoryDocument.self, from: data))
        } catch {
            throw try setAsideInvalidFile()
        }
    }

    /// Whether the history path is a link, without following it. Nothing there counts as no.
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
        // Sorted keys make equal histories byte-identical; unescaped slashes keep paths readable.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(LaunchHistoryDocument(version: LaunchHistoryDocument.currentVersion, applications: records))
    }

    /// Renames the file to an unused name and returns the error to throw (`movedTo` nil if every rename failed).
    /// `moveItem` never overwrites, so a taken name just fails and the next suffix is tried.
    private func setAsideInvalidFile() throws -> HistoryError {
        let timestamp: String
        do {
            timestamp = try HistoryDateText.timestamp(for: dateProvider.currentDate)
        } catch {
            // Nothing was renamed, which is what `movedTo: nil` says.
            return .unreadable(movedTo: nil)
        }
        for attempt in 1...Self.maximumSetAsideAttempts {
            let candidate = setAsideURL(timestamp: timestamp, attempt: attempt)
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

    /// e.g. `launch-history.unreadable-20261206T101500Z.json`, then `...-2.json` and so on.
    private func setAsideURL(timestamp: String, attempt: Int) -> URL {
        let suffix = attempt == 1 ? "" : "-\(attempt)"
        return directory.appending(
            path: AppConstants.Files.setAsideHistoryPrefix + timestamp + suffix + AppConstants.Files.setAsideHistoryExtension,
            directoryHint: .notDirectory)
    }
}

/// Why valid JSON is still not usable history.
private enum InvalidHistoryError: Error {
    case emptyIdentity
    case repeatedApplication
    case invalidDate
}
