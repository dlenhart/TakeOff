import Foundation
import Testing
import TakeOffCore

struct UsageRankingTests {
    private let now = Date(timeIntervalSince1970: 100 * 86_400 + 3_600)
    private let app = makeApplication("App")

    private func score(count: Int, ageInDays: Int) -> Double {
        var history = LaunchHistory()
        let day = LaunchDay(daysSinceEpoch: LaunchDay(date: now).daysSinceEpoch - ageInDays)
        try! history.add(count, for: app.identity, on: day)
        return UsageRanking.scores(for: [app], history: history, date: now)[app.identity]!
    }

    @Test func todayCountsInFull() {
        #expect(score(count: 4, ageInDays: 0) == 4)
    }

    @Test func halvesEveryFourteenDays() {
        #expect(abs(score(count: 4, ageInDays: 14) - 2) < 1e-9)
    }

    @Test func futureDaysHaveAgeZero() {
        #expect(score(count: 4, ageInDays: -3) == 4)
    }

    @Test func scoreSumsSeveralDays() {
        var history = LaunchHistory()
        let today = LaunchDay(date: now).daysSinceEpoch
        try! history.add(4, for: app.identity, on: LaunchDay(daysSinceEpoch: today))
        try! history.add(4, for: app.identity, on: LaunchDay(daysSinceEpoch: today - 14))
        try! history.add(8, for: app.identity, on: LaunchDay(daysSinceEpoch: today - 28))
        let total = UsageRanking.scores(for: [app], history: history, date: now)[app.identity]!
        #expect(abs(total - 8) < 1e-9)
    }

    @Test func extremeDaysDoNotTrap() {
        var history = LaunchHistory()
        let farPast = ApplicationIdentity(bundleIdentifier: "past", path: "/p")
        let farFuture = ApplicationIdentity(bundleIdentifier: "future", path: "/f")
        try! history.add(5, for: farPast, on: LaunchDay(daysSinceEpoch: Int.min))
        try! history.add(5, for: farFuture, on: LaunchDay(daysSinceEpoch: Int.max))
        let applications = [farPast, farFuture].map { InstalledApplication(identity: $0, name: "x") }
        let scores = UsageRanking.scores(for: applications, history: history, date: now)
        #expect(scores[farPast] == 0)
        #expect(scores[farFuture] == 5)
    }

    @Test func appWithoutHistoryScoresZero() {
        let scores = UsageRanking.scores(for: [app], history: LaunchHistory(), date: now)
        #expect(scores == [app.identity: 0])
    }
}
