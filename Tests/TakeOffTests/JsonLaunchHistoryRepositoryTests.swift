import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
final class JsonLaunchHistoryRepositoryTests {
    /// Swift Testing makes a new instance per test, so every test gets its own directory.
    private let directory: TemporaryDirectory

    init() throws {
        directory = try TemporaryDirectory()
    }

    deinit {
        directory.remove()
    }

    private let safari = ApplicationIdentity(bundleIdentifier: "com.apple.Safari", path: "/Applications/Safari.app")
    private let november30th2026 = LaunchDay(daysSinceEpoch: 20_787)

    private func makeRepository(_ directory: TemporaryDirectory) -> JsonLaunchHistoryRepository {
        JsonLaunchHistoryRepository(directory: directory.url, dateProvider: FixedDateProvider.november30th2026)
    }

    private func history(_ entries: [(ApplicationIdentity, LaunchDay, Int)]) throws -> LaunchHistory {
        var result = LaunchHistory()
        for (identity, day, count) in entries { try result.add(count, for: identity, on: day) }
        return result
    }

    private func bytes(of url: URL) throws -> Data { try Data(contentsOf: url) }

    private func wrapped(_ launches: String, bundleIdentifier: String = "com.apple.Safari", path: String = "/Applications/Safari.app") -> String {
        #"{"version": 1, "applications": [{"bundleIdentifier": "\#(bundleIdentifier)", "path": "\#(path)", "launches": \#(launches)}]}"#
    }

    /// Asserts the full unreadable contract: exact error, original bytes at the set-aside path, nothing else left.
    private func expectSetAside(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try directory.write(text, to: directory.historyFileURL)
        let expectedPath = directory.setAsideFileURL().path(percentEncoded: false)
        #expect(
            throws: HistoryError.unreadable(movedTo: expectedPath), sourceLocation: sourceLocation
        ) { try makeRepository(directory).load() }
        #expect(try bytes(of: directory.setAsideFileURL()) == Data(text.utf8), sourceLocation: sourceLocation)
        #expect(try directory.names() == [directory.setAsideFileURL().lastPathComponent], sourceLocation: sourceLocation)
    }

    // MARK: Loading valid and missing files

    @Test func missingFileLoadsEmptyAndCreatesNothing() throws {
        #expect(try makeRepository(directory).load() == LaunchHistory())
        #expect(try directory.names().isEmpty)
    }

    @Test func missingDirectoryLoadsEmpty() throws {
        let missing = directory.url.appending(path: "not-created", directoryHint: .isDirectory)
        #expect(try JsonLaunchHistoryRepository(directory: missing).load() == LaunchHistory())
        #expect(try directory.names().isEmpty)
    }

    @Test func schemaExampleDecodesToExactlyTheExpectedCounts() throws {
        try directory.write(wrapped(#"{"2026-11-30": 3}"#), to: directory.historyFileURL)
        let loaded = try makeRepository(directory).load()
        #expect(loaded.identities == [safari])
        #expect(loaded.counts(for: safari) == [november30th2026: 3])
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func applicationWithNoLaunchesLoadsWithoutAnIdentity() throws {
        try directory.write(wrapped("{}"), to: directory.historyFileURL)
        #expect(try makeRepository(directory).load() == LaunchHistory())
    }

    @Test func sameBundleIdentifierAtTwoPathsIsNotARepeat() throws {
        let text = """
        {"version": 1, "applications": [
          {"bundleIdentifier": "a", "path": "/one", "launches": {"2026-11-30": 1}},
          {"bundleIdentifier": "a", "path": "/two", "launches": {"2026-11-30": 2}}]}
        """
        try directory.write(text, to: directory.historyFileURL)
        let loaded = try makeRepository(directory).load()
        #expect(loaded.identities.count == 2)
    }

    // MARK: Saving

    @Test func roundTripPreservesEquality() throws {
        let mail = ApplicationIdentity(bundleIdentifier: "com.apple.mail", path: "/System/Applications/Mail.app")
        let original = try history([
            (safari, november30th2026, 3),
            (safari, LaunchDay(daysSinceEpoch: 20_000), 7),
            (mail, november30th2026, 1),
            (mail, LaunchDay(daysSinceEpoch: -1), 2),
        ])
        let repository = makeRepository(directory)
        try repository.save(original)
        #expect(try repository.load() == original)
    }

    @Test func nonAsciiPathWithSlashesRoundTrips() throws {
        let identity = ApplicationIdentity(
            bundleIdentifier: "com.example.café", path: "/Applications/Ünï Çode/日本語 \"quoted\" \\ app.app")
        let original = try history([(identity, november30th2026, 4)])
        let repository = makeRepository(directory)
        try repository.save(original)
        #expect(try repository.load() == original)
    }

    @Test func saveWritesExactlyTheSchemaBytes() throws {
        let mail = ApplicationIdentity(bundleIdentifier: "com.apple.mail", path: "/System/Applications/Mail.app")
        try makeRepository(directory).save(history([
            (mail, november30th2026, 1),
            (safari, november30th2026, 3),
            (safari, LaunchDay(daysSinceEpoch: 0), 2),
        ]))
        let expected = """
        {
          "applications" : [
            {
              "bundleIdentifier" : "com.apple.Safari",
              "launches" : {
                "1970-01-01" : 2,
                "2026-11-30" : 3
              },
              "path" : "/Applications/Safari.app"
            },
            {
              "bundleIdentifier" : "com.apple.mail",
              "launches" : {
                "2026-11-30" : 1
              },
              "path" : "/System/Applications/Mail.app"
            }
          ],
          "version" : 1
        }
        """
        #expect(try bytes(of: directory.historyFileURL) == Data(expected.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func applicationsSortByBundleIdentifierThenPathAndEqualHistoriesGiveEqualBytes() throws {
        let entries = (0..<8).map { index in
            (ApplicationIdentity(bundleIdentifier: "id\(index % 3)", path: "/p\(7 - index)"), november30th2026, index + 1)
        }
        let repository = makeRepository(directory)
        try repository.save(history(entries))
        let first = try bytes(of: directory.historyFileURL)
        try repository.save(history(entries.reversed()))
        #expect(try bytes(of: directory.historyFileURL) == first)

        let text = try #require(String(data: first, encoding: .utf8))
        let paths = text.split(separator: "\n").filter { $0.contains("\"path\"") }.map { $0.trimmingCharacters(in: .whitespaces) }
        let expectedOrder = entries
            .sorted { ($0.0.bundleIdentifier, $0.0.path) < ($1.0.bundleIdentifier, $1.0.path) }
            .map { "\"path\" : \"\($0.0.path)\"" }
        #expect(paths == expectedOrder)
    }

    @Test func emptyHistoryWritesNoApplicationsAndLoadsEmpty() throws {
        let repository = makeRepository(directory)
        try repository.save(LaunchHistory())
        let expected = "{\n  \"applications\" : [\n\n  ],\n  \"version\" : 1\n}"
        #expect(try bytes(of: directory.historyFileURL) == Data(expected.utf8))
        #expect(try repository.load() == LaunchHistory())
    }

    @Test func saveCreatesMissingDirectoriesWithIntermediates() throws {
        let nested = directory.url.appending(path: "a/b/c", directoryHint: .isDirectory)
        let original = try history([(safari, november30th2026, 1)])
        let repository = JsonLaunchHistoryRepository(directory: nested)
        try repository.save(original)
        #expect(try repository.load() == original)
    }

    @Test func boundaryDaysRoundTrip() throws {
        let first = LaunchDay(daysSinceEpoch: -719_162)
        let last = LaunchDay(daysSinceEpoch: 2_932_896)
        let original = try history([(safari, first, 1), (safari, last, 2)])
        let repository = makeRepository(directory)
        try repository.save(original)
        let text = try #require(String(data: bytes(of: directory.historyFileURL), encoding: .utf8))
        #expect(text.contains("\"0001-01-01\" : 1") && text.contains("\"9999-12-31\" : 2"))
        #expect(try repository.load() == original)
    }

    @Test func saveInReadOnlyDirectoryThrowsUnwritableAndKeepsOldBytes() throws {
        let repository = makeRepository(directory)
        try repository.save(history([(safari, november30th2026, 1)]))
        let oldBytes = try bytes(of: directory.historyFileURL)
        try directory.setPermissions(0o555, of: directory.url)

        let failure = #expect(throws: HistoryError.self) {
            try repository.save(history([(safari, november30th2026, 99)]))
        }
        guard case .unwritable(let reason) = failure else {
            Issue.record("Expected unwritable, got \(String(describing: failure))")
            return
        }
        #expect(!reason.isEmpty)
        try directory.setPermissions(0o755, of: directory.url)
        #expect(try bytes(of: directory.historyFileURL) == oldBytes)
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func saveReplacesTheFileInsteadOfRewritingItInPlace() throws {
        let repository = makeRepository(directory)
        try repository.save(history([(safari, november30th2026, 1)]))
        let path = directory.historyFileURL.path(percentEncoded: false)
        let identifierBefore = try #require(FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber] as? Int)
        try repository.save(history([(safari, november30th2026, 2)]))
        let identifierAfter = try #require(FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber] as? Int)
        // An in-place rewrite keeps the file number; the atomic write-then-rename gives a new one.
        #expect(identifierBefore != identifierAfter)
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func saveWhereDirectoryPathIsAFileThrowsUnwritable() throws {
        let blocker = directory.url.appending(path: "blocker", directoryHint: .notDirectory)
        try directory.write("not a directory", to: blocker)
        let repository = JsonLaunchHistoryRepository(directory: blocker)
        #expect(throws: HistoryError.self) { try repository.save(LaunchHistory()) }
        #expect(try bytes(of: blocker) == Data("not a directory".utf8))
    }

    @Test(arguments: [-719_163, 2_932_897, Int.min, Int.max])
    func dayOutsideSupportedYearsThrowsUnwritableAndKeepsOldBytes(daysSinceEpoch: Int) throws {
        let repository = makeRepository(directory)
        try repository.save(history([(safari, november30th2026, 1)]))
        let oldBytes = try bytes(of: directory.historyFileURL)

        let failure = #expect(throws: HistoryError.self) {
            try repository.save(history([(safari, LaunchDay(daysSinceEpoch: daysSinceEpoch), 1)]))
        }
        guard case .unwritable(let reason) = failure else {
            Issue.record("Expected unwritable, got \(String(describing: failure))")
            return
        }
        #expect(reason.contains("0001 to 9999"))
        #expect(try bytes(of: directory.historyFileURL) == oldBytes)
        #expect(try directory.names() == ["launch-history.json"])
    }

    // MARK: Invalid files are set aside

    @Test(arguments: [
        "",
        "not json",
        #"{"version": 1, "applications": ["#,
        "[]",
        "null",
        #"{"applications": []}"#,
        #"{"version": "1", "applications": []}"#,
        #"{"version": null, "applications": []}"#,
        #"{"version": true, "applications": []}"#,
        #"{"version": 1.5, "applications": []}"#,
        #"{"version": 0, "applications": []}"#,
        #"{"version": -1, "applications": []}"#,
        #"{"version": 1}"#,
        #"{"version": 1, "applications": {}}"#,
        #"{"version": 1, "applications": ["text"]}"#,
        #"{"version": 1, "applications": [{"bundleIdentifier": "a", "path": "/a"}]}"#,
        #"{"version": 1, "applications": [{"bundleIdentifier": 1, "path": "/a", "launches": {}}]}"#,
        #"{"version": 1, "applications": [{"bundleIdentifier": "a", "path": "/a", "launches": []}]}"#,
        #"{"version": 1, "applications": [{"bundleIdentifier": "a", "path": "/a", "launches": {"2026-11-30": "3"}}]}"#,
    ])
    func malformedOrWronglyShapedFileIsSetAside(text: String) throws {
        try expectSetAside(text)
    }

    @Test func emptyBundleIdentifierIsSetAside() throws {
        try expectSetAside(wrapped(#"{"2026-11-30": 1}"#, bundleIdentifier: ""))
    }

    @Test func emptyPathIsSetAside() throws {
        try expectSetAside(wrapped(#"{"2026-11-30": 1}"#, path: ""))
    }

    @Test func repeatedApplicationIsSetAside() throws {
        try expectSetAside("""
        {"version": 1, "applications": [
          {"bundleIdentifier": "a", "path": "/a", "launches": {"2026-11-30": 1}},
          {"bundleIdentifier": "a", "path": "/a", "launches": {"2026-11-29": 1}}]}
        """)
    }

    @Test(arguments: ["0", "-1", "1.5", "9223372036854775808", #""3""#, "null"])
    func unacceptableCountIsSetAside(count: String) throws {
        try expectSetAside(wrapped(#"{"2026-11-30": \#(count)}"#))
    }

    @Test(arguments: [
        "2026-02-30", "2026-1-5", "2026-11-30x", " 2026-11-30", "2026-11-30 ", "0000-01-01", "2026-13-01",
        "2026-00-10", "2026-11-00", "2026-11-31", "2100-02-29", "10000-01-01", "20261130", "2026/11/30",
        "２０２６-11-30", "", "2026-11-30T00:00:00Z", "abcd-ef-gh", "2026-11-3\u{0}",
    ])
    func invalidDateIsSetAside(dayText: String) throws {
        try expectSetAside(wrapped("{\"\(dayText)\": 1}"))
    }

    @Test func oneInvalidDayAmongValidOnesSetsTheWholeFileAside() throws {
        try expectSetAside(wrapped(#"{"2026-11-30": 1, "2026-02-30": 1}"#))
    }

    @Test func setAsideNameUsesTheUtcTimestampOfTheDateProvider() throws {
        try directory.write("garbage", to: directory.historyFileURL)
        let expectedName = "launch-history.unreadable-20261130T123456Z.json"
        #expect(throws: HistoryError.unreadable(movedTo: directory.url.appending(path: expectedName).path(percentEncoded: false))) {
            try makeRepository(directory).load()
        }
    }

    @Test func unusableClockLeavesInvalidFileInPlaceWithoutPath() throws {
        try directory.write("garbage", to: directory.historyFileURL)
        let brokenClock = FixedDateProvider(currentDate: Date(timeIntervalSince1970: .infinity))
        let repository = JsonLaunchHistoryRepository(directory: directory.url, dateProvider: brokenClock)
        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try repository.load() }
        #expect(try bytes(of: directory.historyFileURL) == Data("garbage".utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func collisionNeverOverwritesAnExistingSetAsideFile() throws {
        let earlier = "earlier set-aside file"
        try directory.write(earlier, to: directory.setAsideFileURL())
        try directory.write("garbage", to: directory.historyFileURL)

        #expect(throws: HistoryError.unreadable(movedTo: directory.setAsideFileURL(suffix: "-2").path(percentEncoded: false))) {
            try makeRepository(directory).load()
        }
        #expect(try bytes(of: directory.setAsideFileURL()) == Data(earlier.utf8))
        #expect(try bytes(of: directory.setAsideFileURL(suffix: "-2")) == Data("garbage".utf8))
        #expect(try directory.names().count == 2)
    }

    @Test func twoSetAsidesWithinOneTimestampLeaveBothFilesIntact() throws {
        let repository = makeRepository(directory)
        try directory.write("first bad file", to: directory.historyFileURL)
        #expect(throws: HistoryError.unreadable(movedTo: directory.setAsideFileURL().path(percentEncoded: false))) {
            try repository.load()
        }
        try directory.write("second bad file", to: directory.historyFileURL)
        #expect(throws: HistoryError.unreadable(movedTo: directory.setAsideFileURL(suffix: "-2").path(percentEncoded: false))) {
            try repository.load()
        }
        try directory.write("third bad file", to: directory.historyFileURL)
        #expect(throws: HistoryError.unreadable(movedTo: directory.setAsideFileURL(suffix: "-3").path(percentEncoded: false))) {
            try repository.load()
        }
        #expect(try bytes(of: directory.setAsideFileURL()) == Data("first bad file".utf8))
        #expect(try bytes(of: directory.setAsideFileURL(suffix: "-2")) == Data("second bad file".utf8))
        #expect(try bytes(of: directory.setAsideFileURL(suffix: "-3")) == Data("third bad file".utf8))
        #expect(try directory.names().count == 3)
    }

    @Test func nextLoadAfterSetAsideStartsEmptyAndSaveWorks() throws {
        let repository = makeRepository(directory)
        try directory.write("garbage", to: directory.historyFileURL)
        #expect(throws: HistoryError.self) { try repository.load() }
        #expect(try repository.load() == LaunchHistory())
        let fresh = try history([(safari, november30th2026, 1)])
        try repository.save(fresh)
        #expect(try repository.load() == fresh)
        #expect(try bytes(of: directory.setAsideFileURL()) == Data("garbage".utf8))
    }

    // MARK: Failures that leave the file where it is

    @Test(arguments: [
        #"{"version": 2, "applications": []}"#,
        #"{"version": 2, "applications": "not even the version 1 shape"}"#,
        #"{"version": 2}"#,
        #"{"version": 2, "applications": [{"bundleIdentifier": "", "path": "", "launches": {"2026-02-30": 0}}]}"#,
    ])
    func versionTwoThrowsNewerVersionAndLeavesBytes(text: String) throws {
        try directory.write(text, to: directory.historyFileURL)
        #expect(throws: HistoryError.fromNewerVersion(2)) { try makeRepository(directory).load() }
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func largeVersionIsReportedWithItsNumber() throws {
        let text = #"{"version": 12345, "garbage": true}"#
        try directory.write(text, to: directory.historyFileURL)
        #expect(throws: HistoryError.fromNewerVersion(12345)) { try makeRepository(directory).load() }
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func fileThatCannotBeReadIsNotMovedAside() throws {
        let text = wrapped(#"{"2026-11-30": 3}"#)
        try directory.write(text, to: directory.historyFileURL)
        try directory.setPermissions(0o000, of: directory.historyFileURL)

        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        try directory.setPermissions(0o644, of: directory.historyFileURL)
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func historyPathThatIsADirectoryIsNotMovedAside() throws {
        try FileManager.default.createDirectory(at: directory.historyFileURL, withIntermediateDirectories: false)
        let child = directory.historyFileURL.appending(path: "child.txt")
        try directory.write("inside", to: child)

        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        #expect(try bytes(of: child) == Data("inside".utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func failedRenameThrowsUnreadableWithoutPathAndKeepsOriginal() throws {
        try directory.write("garbage", to: directory.historyFileURL)
        try directory.setPermissions(0o555, of: directory.url)

        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        try directory.setPermissions(0o755, of: directory.url)
        #expect(try bytes(of: directory.historyFileURL) == Data("garbage".utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    // MARK: Symbolic links and folders

    private func makeLink(pointingTo destination: String) throws -> URL {
        try FileManager.default.createSymbolicLink(atPath: directory.historyFileURL.path(percentEncoded: false), withDestinationPath: destination)
        return directory.historyFileURL
    }

    private func expectLinkUnchanged(_ link: URL, destination: String) throws {
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path(percentEncoded: false)) == destination)
    }

    private func makeLiveLink(targetText: String) throws -> (link: URL, target: URL) {
        let target = directory.url.appending(path: "target.json", directoryHint: .notDirectory)
        try directory.write(targetText, to: target)
        return (try makeLink(pointingTo: target.path(percentEncoded: false)), target)
    }

    @Test func loadRefusesALiveSymbolicLinkWithoutReadingOrMovingIt() throws {
        let (link, target) = try makeLiveLink(targetText: wrapped(#"{"2026-11-30": 3}"#))
        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        try expectLinkUnchanged(link, destination: target.path(percentEncoded: false))
        #expect(try bytes(of: target) == Data(wrapped(#"{"2026-11-30": 3}"#).utf8))
        #expect(try directory.names() == ["launch-history.json", "target.json"])
    }

    @Test func loadRefusesADanglingSymbolicLink() throws {
        let link = try makeLink(pointingTo: "/nonexistent-takeoff-target")
        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        try expectLinkUnchanged(link, destination: "/nonexistent-takeoff-target")
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func saveRefusesALiveSymbolicLinkAndLeavesLinkAndTargetAlone() throws {
        let (link, target) = try makeLiveLink(targetText: "target bytes")
        let failure = #expect(throws: HistoryError.self) { try makeRepository(directory).save(history([(safari, november30th2026, 1)])) }
        guard case .unwritable(let reason) = failure else {
            Issue.record("Expected unwritable, got \(String(describing: failure))")
            return
        }
        #expect(reason.contains("symbolic link"))
        try expectLinkUnchanged(link, destination: target.path(percentEncoded: false))
        #expect(try bytes(of: target) == Data("target bytes".utf8))
        #expect(try directory.names() == ["launch-history.json", "target.json"])
    }

    @Test func saveRefusesADanglingSymbolicLink() throws {
        let link = try makeLink(pointingTo: "/nonexistent-takeoff-target")
        let failure = #expect(throws: HistoryError.self) { try makeRepository(directory).save(LaunchHistory()) }
        guard case .unwritable(let reason) = failure else {
            Issue.record("Expected unwritable, got \(String(describing: failure))")
            return
        }
        #expect(reason.contains("symbolic link"))
        try expectLinkUnchanged(link, destination: "/nonexistent-takeoff-target")
        #expect(!FileManager.default.fileExists(atPath: "/nonexistent-takeoff-target"))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func linkedParentFolderLoadsAndSavesNormally() throws {
        let real = directory.url.appending(path: "real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: false)
        let linked = directory.url.appending(path: "linked", directoryHint: .notDirectory)
        try FileManager.default.createSymbolicLink(atPath: linked.path(percentEncoded: false), withDestinationPath: real.path(percentEncoded: false))
        let repository = JsonLaunchHistoryRepository(directory: linked, dateProvider: FixedDateProvider.november30th2026)
        #expect(try repository.load() == LaunchHistory())
        let original = try history([(safari, november30th2026, 5)])
        try repository.save(original)
        #expect(try repository.load() == original)
        #expect(FileManager.default.fileExists(atPath: real.appending(path: "launch-history.json").path(percentEncoded: false)))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: linked.path(percentEncoded: false)) == real.path(percentEncoded: false))
    }

    @Test func unreadableParentFolderThrowsUnreadableNotEmptyHistory() throws {
        let text = wrapped(#"{"2026-11-30": 3}"#)
        try directory.write(text, to: directory.historyFileURL)
        try directory.setPermissions(0o000, of: directory.url)
        #expect(throws: HistoryError.unreadable(movedTo: nil)) { try makeRepository(directory).load() }
        try directory.setPermissions(0o755, of: directory.url)
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func saveInUnreadableParentFolderThrowsUnwritable() throws {
        let text = wrapped(#"{"2026-11-30": 3}"#)
        try directory.write(text, to: directory.historyFileURL)
        try directory.setPermissions(0o000, of: directory.url)
        #expect(throws: HistoryError.self) { try makeRepository(directory).save(LaunchHistory()) }
        try directory.setPermissions(0o755, of: directory.url)
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
    }

    // MARK: Decoder behaviour pinned on purpose

    @Test func versionWrittenAsOnePointZeroIsAcceptedAsOne() throws {
        // JSONDecoder reads 1.0 as the integer 1; pinned so a Foundation change shows up here.
        try directory.write(#"{"version": 1.0, "applications": []}"#, to: directory.historyFileURL)
        #expect(try makeRepository(directory).load() == LaunchHistory())
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func leadingByteOrderMarkLoadsNormally() throws {
        // Editors on other platforms add a BOM; JSONDecoder skips it, so such a file is not discarded.
        let bom = Data([0xEF, 0xBB, 0xBF])
        try (bom + Data(wrapped(#"{"2026-11-30": 3}"#).utf8)).write(to: directory.historyFileURL)
        #expect(try makeRepository(directory).load().counts(for: safari) == [november30th2026: 3])
        #expect(try directory.names() == ["launch-history.json"])
    }

    @Test func duplicateJsonKeyKeepsTheFirstValue() throws {
        // Accepted: detecting duplicates needs a second parser and TakeOff never writes them. Pinned so a
        // Foundation change in which value wins is noticed.
        try directory.write(wrapped(#"{"2026-11-30": 1, "2026-11-30": 5}"#), to: directory.historyFileURL)
        #expect(try makeRepository(directory).load().counts(for: safari) == [november30th2026: 1])
    }

    @Test func loadOfAValidFileLeavesItUntouched() throws {
        let text = wrapped(#"{"2026-11-30": 3}"#)
        try directory.write(text, to: directory.historyFileURL)
        _ = try makeRepository(directory).load()
        #expect(try bytes(of: directory.historyFileURL) == Data(text.utf8))
        #expect(try directory.names() == ["launch-history.json"])
    }
}

struct HistoryDateTextTests {
    @Test(arguments: [
        ("1970-01-01", 0), ("1969-12-31", -1), ("2026-11-30", 20_787), ("2024-02-29", 19_782),
        ("2000-02-29", 11_016), ("0001-01-01", -719_162), ("9999-12-31", 2_932_896),
    ])
    func textAndDayConvertBothWays(text: String, daysSinceEpoch: Int) throws {
        #expect(HistoryDateText.day(from: text) == LaunchDay(daysSinceEpoch: daysSinceEpoch))
        #expect(try HistoryDateText.text(for: LaunchDay(daysSinceEpoch: daysSinceEpoch)) == text)
    }

    @Test func sampledDaysMatchFoundationsCalendarSince1600() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        // Foundation's Gregorian calendar switches to Julian before 1582, so only compare from 1600.
        for daysSinceEpoch in stride(from: -135_140, through: 2_932_896, by: 37) {
            let text = try HistoryDateText.text(for: LaunchDay(daysSinceEpoch: daysSinceEpoch))
            let components = calendar.dateComponents(
                [.year, .month, .day], from: Date(timeIntervalSince1970: Double(daysSinceEpoch) * 86_400))
            let year = try #require(components.year), month = try #require(components.month), day = try #require(components.day)
            #expect(text == String(format: "%04d-%02d-%02d", year, month, day))
            #expect(HistoryDateText.day(from: text) == LaunchDay(daysSinceEpoch: daysSinceEpoch))
        }
        #expect(try HistoryDateText.text(for: LaunchDay(daysSinceEpoch: -135_140)) == "1600-01-01")
        for daysSinceEpoch in stride(from: -719_162, to: -135_140, by: 101) {
            let text = try HistoryDateText.text(for: LaunchDay(daysSinceEpoch: daysSinceEpoch))
            #expect(HistoryDateText.day(from: text) == LaunchDay(daysSinceEpoch: daysSinceEpoch))
        }
    }

    // The Gregorian calendar repeats exactly every 400 years (146,097 days), so every day of one full
    // cycle plus a spread of 400-year-aligned centuries covers every leap-year pattern. The per-year
    // test below then covers the boundary days of every year from 1 to 9999.
    @Test func everyDayFrom1801To2200RoundTripsInStrictlyIncreasingTextOrder() throws {
        var firstMismatch: String?
        var previousText = ""
        for daysSinceEpoch in -61_726...84_370 {
            let text = try HistoryDateText.text(for: LaunchDay(daysSinceEpoch: daysSinceEpoch))
            let isRoundTrip = HistoryDateText.day(from: text) == LaunchDay(daysSinceEpoch: daysSinceEpoch)
            if !isRoundTrip || text <= previousText {
                firstMismatch = "day \(daysSinceEpoch) gave \(text) after \(previousText)"
                break
            }
            previousText = text
        }
        #expect(firstMismatch == nil, "\(firstMismatch ?? "")")
        #expect(previousText == "2200-12-31")
    }

    @Test func yearBoundaryAndLeapDaysOfEveryYear1To9999RoundTripInOrder() throws {
        var firstMismatch: String?
        var previousText = ""
        var previousDay: LaunchDay?
        func isLeap(_ year: Int) -> Bool { year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) }
        func check(_ text: String, followsPreviousDirectly: Bool) {
            guard firstMismatch == nil else { return }
            guard let day = HistoryDateText.day(from: text), (try? HistoryDateText.text(for: day)) == text else {
                firstMismatch = "\(text) did not round trip"
                return
            }
            let isDirectSuccessor = previousDay.map { day.daysSinceEpoch == $0.daysSinceEpoch + 1 } ?? true
            if text <= previousText || (followsPreviousDirectly && !isDirectSuccessor) {
                firstMismatch = "\(text) is out of order after \(previousText)"
                return
            }
            previousText = text
            previousDay = day
        }
        for year in 1...9999 {
            let label = String(repeating: "0", count: 4 - String(year).count) + String(year)
            check("\(label)-01-01", followsPreviousDirectly: year != 1)
            check("\(label)-02-28", followsPreviousDirectly: false)
            if isLeap(year) {
                check("\(label)-02-29", followsPreviousDirectly: true)
            } else if HistoryDateText.day(from: "\(label)-02-29") != nil {
                firstMismatch = "\(label)-02-29 was accepted in a non-leap year"
            }
            check("\(label)-03-01", followsPreviousDirectly: true)
            check("\(label)-12-31", followsPreviousDirectly: false)
        }
        #expect(firstMismatch == nil, "\(firstMismatch ?? "")")
        #expect(previousText == "9999-12-31")
    }

    @Test(arguments: ["2100-02-29", "2026-02-29", "1900-02-29", "2026-04-31"])
    func impossibleLeapAndMonthDatesAreRejected(text: String) {
        #expect(HistoryDateText.day(from: text) == nil)
    }

    @Test func timestampFormatsUtcInstants() throws {
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: 1_796_042_096)) == "20261130T123456Z")
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: 0)) == "19700101T000000Z")
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: -1)) == "19691231T235959Z")
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: 1_796_042_096.9)) == "20261130T123456Z")
    }

    @Test func timestampOutsideSupportedYearsThrows() throws {
        for seconds in [253_402_300_800.0, -62_135_596_801.0, .infinity, -.infinity, .nan] {
            #expect(throws: HistoryDateTextError.outOfSupportedRange) {
                try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: seconds))
            }
        }
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: 253_402_300_799)) == "99991231T235959Z")
        #expect(try HistoryDateText.timestamp(for: Date(timeIntervalSince1970: -62_135_596_800)) == "00010101T000000Z")
    }
}

struct SystemDateProviderTests {
    @Test func returnsTheCurrentTime() {
        let before = Date()
        let reading = SystemDateProvider().currentDate
        let after = Date()
        #expect(before <= reading && reading <= after)
    }
}
