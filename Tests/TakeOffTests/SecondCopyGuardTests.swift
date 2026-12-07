import Foundation
import Testing
@testable import TakeOff

@MainActor
struct SecondCopyGuardTests {
    private func makeFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "TakeOffLock-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    @Test func theFirstCopyRunsAndASecondCopyIsDetected() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let firstCopy = SecondCopyGuard(lock: InstanceLock(fileURL: folder.appending(path: "TakeOff.lock")))
        let secondCopy = SecondCopyGuard(lock: InstanceLock(fileURL: folder.appending(path: "TakeOff.lock")))
        #expect(try !firstCopy.isAnotherCopyRunning())
        #expect(try secondCopy.isAnotherCopyRunning())
    }

    /// The lock belongs to the process; when the first copy ends, macOS drops it and a new copy may run.
    @Test func aReleasedLockLetsTheNextCopyRun() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appending(path: "TakeOff.lock")
        var firstLock: InstanceLock? = InstanceLock(fileURL: fileURL)
        #expect(try firstLock?.acquire() == true)
        firstLock = nil
        #expect(try InstanceLock(fileURL: fileURL).acquire())
    }

    @Test func acquiringAHeldLockAgainKeepsIt() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lock = InstanceLock(fileURL: folder.appending(path: "TakeOff.lock"))
        #expect(try lock.acquire())
        #expect(try lock.acquire())
    }

    @Test func aLinkAtTheLockPathIsRefusedAndItsTargetLeftAlone() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: "target.txt")
        try Data("keep".utf8).write(to: target)
        let lockURL = folder.appending(path: "TakeOff.lock")
        try FileManager.default.createSymbolicLink(at: lockURL, withDestinationURL: target)
        #expect(throws: POSIXError.self) { try InstanceLock(fileURL: lockURL).acquire() }
        #expect(try Data(contentsOf: target) == Data("keep".utf8))
    }

    @Test func aLockFileThatCannotBeCreatedThrows() throws {
        let folder = makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // A plain file where the folder should be makes the folder impossible to create.
        try Data().write(to: folder)
        let lock = InstanceLock(fileURL: folder.appending(path: "TakeOff.lock"))
        #expect(throws: (any Error).self) { try lock.acquire() }
    }
}

/// Checks the bundle template against the code that depends on it, and the VERSION file the build script copies.
struct BundleConfigurationTests {
    private let projectRoot = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func theInfoPlistNamesTakeOffAsAMenuBarAppWithItsBundleIdentifierAndIcon() throws {
        let data = try Data(contentsOf: projectRoot.appending(path: "Resources/Info.plist"))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["CFBundleIdentifier"] as? String == "local.takeoff.launcher")
        #expect(plist["CFBundleIconFile"] as? String == "AppIcon")
        #expect(plist["LSUIElement"] as? Bool == true)
        #expect(plist["CFBundleExecutable"] as? String == "TakeOff")
        #expect(plist["CFBundleShortVersionString"] != nil && plist["CFBundleVersion"] != nil)
    }

    @Test func theVersionFileHoldsOneVersionLine() throws {
        let text = try String(contentsOf: projectRoot.appending(path: "VERSION"), encoding: .utf8)
        let version = text.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(version.wholeMatch(of: /[0-9]+(\.[0-9]+){0,2}/) != nil)
        #expect(!version.contains("\n"))
    }
}
