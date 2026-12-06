import Foundation

/// Scores applications by recency-weighted launch counts.
public enum UsageRanking {
    private static let halfLifeInDays = 14.0

    /// Returns a score for every given app; 0 when it has no history.
    /// Each launch halves in weight every 14 days, and future days count as today.
    public static func scores(
        for applications: [InstalledApplication],
        history: LaunchHistory,
        date: Date
    ) -> [ApplicationIdentity: Double] {
        let today = LaunchDay(date: date)
        var scoresByIdentity: [ApplicationIdentity: Double] = [:]
        for application in applications {
            let identity = application.identity
            scoresByIdentity[identity] = history.counts(for: identity).reduce(0.0) { total, entry in
                // Double arithmetic: Int subtraction would trap on extreme day values.
                let ageInDays = max(0, Double(today.daysSinceEpoch) - Double(entry.key.daysSinceEpoch))
                let decay = pow(0.5, ageInDays / halfLifeInDays)
                return total + Double(entry.value) * decay
            }
        }
        return scoresByIdentity
    }
}
