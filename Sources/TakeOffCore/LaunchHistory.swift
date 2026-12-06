import Foundation

/// A UTC calendar day, counted from 1970-01-01.
public struct LaunchDay: Hashable, Comparable, Sendable {
    /// Days since 1970-01-01; negative before it.
    public let daysSinceEpoch: Int

    private static let secondsPerDay = 86_400.0

    /// Creates a day from its offset.
    public init(daysSinceEpoch: Int) {
        self.daysSinceEpoch = daysSinceEpoch
    }

    /// The UTC day containing `date`. Rounds down so dates before 1970 land on the right day.
    public init(date: Date) {
        let flooredDays = (date.timeIntervalSince1970 / Self.secondsPerDay).rounded(.down)
        precondition(
            flooredDays.isFinite && flooredDays >= Double(Int.min) && flooredDays < Double(Int.max),
            "LaunchDay requires a finite date within the range of Int days since the epoch"
        )
        self.daysSinceEpoch = Int(flooredDays)
    }

    /// Earlier days sort first.
    public static func < (lhs: LaunchDay, rhs: LaunchDay) -> Bool {
        lhs.daysSinceEpoch < rhs.daysSinceEpoch
    }
}

/// Thrown for an invalid change to launch history.
public enum LaunchHistoryError: Error, Equatable, Sendable {
    /// The count was zero or less.
    case nonPositiveCount
    /// The total would pass `Int.max`, which only a corrupt file could cause.
    case countOverflow
}

/// Launch counts per app per UTC day.
public struct LaunchHistory: Equatable, Sendable {
    private var countsByIdentity: [ApplicationIdentity: [LaunchDay: Int]] = [:]

    /// An empty history.
    public init() {}

    /// Adds `count` launches to the day. Throws, leaving history unchanged, for a count below 1 or an overflow.
    public mutating func add(_ count: Int, for identity: ApplicationIdentity, on day: LaunchDay) throws {
        guard count > 0 else { throw LaunchHistoryError.nonPositiveCount }
        let existingCount = countsByIdentity[identity]?[day] ?? 0
        let (newCount, isOverflow) = existingCount.addingReportingOverflow(count)
        guard !isOverflow else { throw LaunchHistoryError.countOverflow }
        countsByIdentity[identity, default: [:]][day] = newCount
    }

    /// One app's counts by day; empty when it has none.
    public func counts(for identity: ApplicationIdentity) -> [LaunchDay: Int] {
        countsByIdentity[identity] ?? [:]
    }

    /// Every app with at least one count.
    public var identities: Set<ApplicationIdentity> {
        Set(countsByIdentity.keys)
    }

    /// Drops days before `cutoff`, and apps left with none.
    public func pruned(before cutoff: LaunchDay) -> LaunchHistory {
        var result = LaunchHistory()
        for (identity, countsByDay) in countsByIdentity {
            let keptCounts = countsByDay.filter { $0.key >= cutoff }
            if keptCounts.isEmpty { continue }
            result.countsByIdentity[identity] = keptCounts
        }
        return result
    }

    /// Moves a missing app's history onto its replacement (ADR 0002).
    ///
    /// Only when exactly one installed app has the same bundle ID, it has no history yet, and no other missing app
    /// shares that ID. Decisions read the original history, so iteration order doesn't matter.
    public func reconciled(with installedApplications: [InstalledApplication]) -> LaunchHistory {
        let installedIdentities = Set(installedApplications.map(\.identity))
        let missingIdentities = identities.subtracting(installedIdentities)
        let missingCountByBundleIdentifier = Dictionary(grouping: missingIdentities, by: \.bundleIdentifier)
            .mapValues(\.count)

        var result = self
        for missingIdentity in missingIdentities {
            guard missingCountByBundleIdentifier[missingIdentity.bundleIdentifier] == 1 else { continue }
            let candidates = installedIdentities.filter { $0.bundleIdentifier == missingIdentity.bundleIdentifier }
            guard candidates.count == 1, let candidate = candidates.first else { continue }
            guard countsByIdentity[candidate] == nil else { continue }
            result.countsByIdentity[candidate] = countsByIdentity[missingIdentity]
            result.countsByIdentity[missingIdentity] = nil
        }
        return result
    }
}
