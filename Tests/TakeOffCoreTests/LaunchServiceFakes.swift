import Foundation
import TakeOffCore

/// Shared, ordered record of port calls, so tests can assert sequence across fakes.
@MainActor final class CallLog {
    private(set) var events: [String] = []

    func record(_ event: String) {
        events.append(event)
    }
}

struct FakeFailure: Error, Equatable {}

/// A clock tests can advance; the lock satisfies `Sendable` without actor isolation.
final class MutableDateProvider: DateProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ date: Date) {
        self.date = date
    }

    var currentDate: Date {
        lock.withLock { date }
    }

    func advance(to newDate: Date) {
        lock.withLock { date = newDate }
    }
}

@MainActor final class FakeLauncher: ApplicationLauncher {
    var openError: (any Error)?
    /// When true, `open` suspends until `resumeNextOpen()` so tests can interleave launches.
    var isHoldingOpens = false
    private(set) var openedApplications: [InstalledApplication] = []
    private var heldOpens: [CheckedContinuation<Void, Never>] = []
    private let log: CallLog

    init(log: CallLog) {
        self.log = log
    }

    var heldOpenCount: Int { heldOpens.count }

    func open(_ application: InstalledApplication) async throws {
        openedApplications.append(application)
        if isHoldingOpens {
            await withCheckedContinuation { heldOpens.append($0) }
        }
        log.record("open")
        if let openError { throw openError }
    }

    func resumeNextOpen() {
        heldOpens.removeFirst().resume()
    }
}

@MainActor final class FakeRepository: LaunchHistoryRepository {
    var loadResult: Result<LaunchHistory, any Error> = .success(LaunchHistory())
    var saveError: (any Error)?
    private(set) var savedHistories: [LaunchHistory] = []
    private let log: CallLog

    init(log: CallLog) {
        self.log = log
    }

    func load() throws -> LaunchHistory {
        try loadResult.get()
    }

    func save(_ history: LaunchHistory) throws {
        log.record("save")
        savedHistories.append(history)
        if let saveError { throw saveError }
    }
}
