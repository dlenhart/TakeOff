import Foundation

/// A calendar day in UTC, counted from 1970-01-01.
public struct LaunchDay: Hashable, Comparable, Sendable {
    /// Whole UTC days since 1970-01-01; negative before the epoch.
    public let daysSinceEpoch: Int

    private static let secondsPerDay = 86_400.0

    /// Creates a day directly from its epoch offset, for stored or computed values.
    public init(daysSinceEpoch: Int) {
        self.daysSinceEpoch = daysSinceEpoch
    }

    /// Creates the UTC day containing `date`, which must be finite and within `Int` days of the epoch.
    ///
    /// Floor division keeps dates before 1970 on the correct (earlier) day.
    public init(date: Date) {
        let flooredDays = (date.timeIntervalSince1970 / Self.secondsPerDay).rounded(.down)
        precondition(
            flooredDays.isFinite && flooredDays >= Double(Int.min) && flooredDays < Double(Int.max),
            "LaunchDay requires a finite date within the range of Int days since the epoch"
        )
        self.daysSinceEpoch = Int(flooredDays)
    }

    /// Orders days chronologically.
    public static func < (lhs: LaunchDay, rhs: LaunchDay) -> Bool {
        lhs.daysSinceEpoch < rhs.daysSinceEpoch
    }
}

/// Raised when launch history is given an invalid change.
public enum LaunchHistoryError: Error, Equatable, Sendable {
    /// A launch count of zero or less was supplied; counts record launches that happened.
    case nonPositiveCount
    /// Adding the count would exceed `Int.max`, as a corrupt stored history could cause.
    case countOverflow
}

/// Launch counts per application per UTC day.
public struct LaunchHistory: Equatable, Sendable {
    private var countsByIdentity: [ApplicationIdentity: [LaunchDay: Int]] = [:]

    /// Creates an empty history.
    public init() {}

    /// Adds `count` launches onto whatever the day already holds.
    /// Throws `nonPositiveCount` for zero or less and `countOverflow` when the sum would exceed
    /// `Int.max`; history is unchanged in both cases.
    public mutating func add(_ count: Int, for identity: ApplicationIdentity, on day: LaunchDay) throws {
        guard count > 0 else { throw LaunchHistoryError.nonPositiveCount }
        let existingCount = countsByIdentity[identity]?[day] ?? 0
        let (newCount, isOverflow) = existingCount.addingReportingOverflow(count)
        guard !isOverflow else { throw LaunchHistoryError.countOverflow }
        countsByIdentity[identity, default: [:]][day] = newCount
    }

    /// The recorded counts for one application, empty when it has none.
    public func counts(for identity: ApplicationIdentity) -> [LaunchDay: Int] {
        countsByIdentity[identity] ?? [:]
    }

    /// Every identity that has at least one count.
    public var identities: Set<ApplicationIdentity> {
        Set(countsByIdentity.keys)
    }

    /// Drops days strictly before `cutoff`, and identities left with no days.
    public func pruned(before cutoff: LaunchDay) -> LaunchHistory {
        var result = LaunchHistory()
        for (identity, countsByDay) in countsByIdentity {
            let keptCounts = countsByDay.filter { $0.key >= cutoff }
            if keptCounts.isEmpty { continue }
            result.countsByIdentity[identity] = keptCounts
        }
        return result
    }

    /// Moves history of an uninstalled or relocated app onto its replacement (ADR 0002).
    ///
    /// An identity missing from `installedApplications` is inherited only when exactly one
    /// installed app shares its bundle identifier, that app has no history, and no other
    /// missing identity shares the bundle identifier. Otherwise the history is kept as is.
    /// Every decision reads the original history, so the result is independent of iteration order.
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
