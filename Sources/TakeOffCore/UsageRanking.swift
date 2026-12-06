import Foundation

/// Scores apps by launch count, weighted toward recent days.
public enum UsageRanking {
    private static let halfLifeInDays = 14.0

    /// A score for each app (0 with no history). A launch's weight halves every `halfLifeInDays`; future days count as today.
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
                // Double, because Int subtraction could trap on extreme days.
                let ageInDays = max(0, Double(today.daysSinceEpoch) - Double(entry.key.daysSinceEpoch))
                let decay = pow(0.5, ageInDays / halfLifeInDays)
                return total + Double(entry.value) * decay
            }
        }
        return scoresByIdentity
    }
}
