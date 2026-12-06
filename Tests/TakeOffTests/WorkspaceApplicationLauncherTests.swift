import AppKit
import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct WorkspaceApplicationLauncherTests {
    private struct Refusal: LocalizedError {
        var errorDescription: String? { "refused by test" }
    }

    /// Records every call in order, so the order of existence check and open is checkable.
    private final class CallLog {
        var calls: [String] = []
        var openedConfiguration: NSWorkspace.OpenConfiguration?
        var openedURL: URL?
        var isPresent = true
    }

    private let safari = InstalledApplication(
        identity: ApplicationIdentity(bundleIdentifier: "com.apple.Safari", path: "/Applications/Safari.app"), name: "Safari")

    private func makeLauncher(_ log: CallLog, openError: Error? = nil, removesBundleWhenOpening: Bool = false) -> WorkspaceApplicationLauncher {
        WorkspaceApplicationLauncher(
            applicationExists: { _ in
                log.calls.append("exists")
                return log.isPresent
            },
            openApplication: { url, configuration in
                log.calls.append("open")
                log.openedURL = url
                log.openedConfiguration = configuration
                if removesBundleWhenOpening { log.isPresent = false }
                if let openError { throw openError }
            })
    }

    @Test func missingApplicationThrowsWithoutOpening() async {
        let log = CallLog()
        log.isPresent = false
        await #expect(throws: LaunchError.applicationMissing(name: "Safari")) { try await makeLauncher(log).open(safari) }
        #expect(log.calls == ["exists"])
    }

    @Test func presentApplicationIsOpenedAfterTheCheckAndActivates() async throws {
        let log = CallLog()
        try await makeLauncher(log).open(safari)
        #expect(log.calls == ["exists", "open"])
        #expect(log.openedConfiguration?.activates == true)
        #expect(log.openedURL?.path(percentEncoded: false) == "/Applications/Safari.app")
    }

    @Test func failureWhileTheBundleIsStillThereIsARejectionWithTheReason() async {
        let log = CallLog()
        await #expect(throws: LaunchError.launchRejected(name: "Safari", reason: "refused by test")) {
            try await makeLauncher(log, openError: Refusal()).open(safari)
        }
    }

    @Test func failureBecauseTheBundleVanishedIsMissing() async {
        let log = CallLog()
        await #expect(throws: LaunchError.applicationMissing(name: "Safari")) {
            try await makeLauncher(log, openError: Refusal(), removesBundleWhenOpening: true).open(safari)
        }
    }
}
