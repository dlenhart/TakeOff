import Testing
import TakeOffCore

struct NameMatcherTests {
    private func names(
        matching query: String,
        among applications: [InstalledApplication]? = nil,
        scores: [String: Double] = ["Visual Studio Code": 10]
    ) -> [String] {
        let pool = applications ?? ["Visual Studio Code", "Calendar", "Café", "Cafe Latte"].map { makeApplication($0) }
        let scoresByIdentity = Dictionary(
            uniqueKeysWithValues: pool.compactMap { application in
                scores[application.name].map { (application.identity, $0) }
            }
        )
        return NameMatcher.matches(query: query, in: pool, scores: scoresByIdentity).map(\.name)
    }

    @Test func nameStartOutranksLaterWordStartDespiteScore() {
        #expect(names(matching: "c") == ["Café", "Cafe Latte", "Calendar", "Visual Studio Code"])
    }

    @Test func caseAndDiacriticsAreFolded() {
        #expect(names(matching: "CAFÉ") == ["Café", "Cafe Latte"])
        #expect(names(matching: "cafe") == ["Café", "Cafe Latte"])
    }

    @Test func wordStartAfterHyphenAndPeriodMatches() {
        let pool = [makeApplication("Foo-Bar"), makeApplication("Foo.Baz"), makeApplication("FooBar")]
        #expect(names(matching: "ba", among: pool, scores: [:]) == ["Foo-Bar", "Foo.Baz"])
    }

    @Test func decomposedAccentInNameMatchesPrecomposedQuery() {
        let pool = [makeApplication("Cafe\u{0301} Noir")]
        #expect(names(matching: "caf\u{00E9}", among: pool, scores: [:]) == ["Cafe\u{0301} Noir"])
    }

    @Test func sharpSFoldsToDoubleS() {
        let pool = [makeApplication("Straße")]
        #expect(names(matching: "strasse", among: pool, scores: [:]) == ["Straße"])
        #expect(names(matching: "straße", among: pool, scores: [:]) == ["Straße"])
    }

    @Test func midWordTextDoesNotMatch() {
        #expect(names(matching: "ode").isEmpty)
    }

    @Test func queryMayContinuePastAWordBoundary() {
        #expect(names(matching: "visual st") == ["Visual Studio Code"])
        #expect(names(matching: "  studio ") == ["Visual Studio Code"])
    }

    @Test func emptyOrWhitespaceQueryReturnsEveryAppSorted() {
        #expect(names(matching: "") == ["Visual Studio Code", "Café", "Cafe Latte", "Calendar"])
        #expect(names(matching: "   ") == names(matching: ""))
    }

    @Test func higherScoreWinsWithinEqualQuality() {
        #expect(names(matching: "ca", scores: ["Calendar": 5, "Café": 1, "Cafe Latte": 0]) == ["Calendar", "Café", "Cafe Latte"])
    }

    @Test func tiesBreakByNameThenPath() {
        let second = makeApplication("Same", path: "/b/Same.app")
        let first = makeApplication("Same", path: "/a/Same.app")
        let result = NameMatcher.matches(query: "s", in: [second, first], scores: [:])
        #expect(result.map(\.identity.path) == ["/a/Same.app", "/b/Same.app"])
    }

    private func orderedNames(
        query: String = "",
        _ apps: [InstalledApplication],
        scores: [Double],
        prioritizedIdentities: [InstalledApplication]
    ) -> [String] {
        let scoresByIdentity = Dictionary(uniqueKeysWithValues: zip(apps.map(\.identity), scores))
        return NameMatcher.matches(
            query: query,
            in: apps,
            scores: scoresByIdentity,
            prioritizedIdentities: prioritizedIdentities.map(\.identity)
        ).map(\.name)
    }

    @Test func prioritizedAppsComeFirstWithAnEmptyQuery() {
        let apps = ["A", "B", "C"].map { makeApplication($0) }
        #expect(orderedNames(apps, scores: [5, 1, 0], prioritizedIdentities: [apps[2]]) == ["C", "A", "B"])
    }

    @Test func prioritizedAppsKeepTheGivenOrderWhateverTheirScores() {
        let apps = ["A", "B", "C"].map { makeApplication($0) }
        #expect(orderedNames(apps, scores: [0, 9, 1], prioritizedIdentities: [apps[2], apps[1]]) == ["C", "B", "A"])
    }

    @Test func matchQualityStillComesBeforePriority() {
        let apps = [makeApplication("Calendar"), makeApplication("Big Calculator")]
        #expect(orderedNames(query: "ca", apps, scores: [0, 0], prioritizedIdentities: [apps[1]]) == ["Calendar", "Big Calculator"])
    }

    @Test func withinOneMatchQualityPicksKeepTheGivenOrder() {
        let apps = [makeApplication("Calculator"), makeApplication("Calendar")]
        #expect(orderedNames(query: "ca", apps, scores: [9, 0], prioritizedIdentities: [apps[1], apps[0]]) == ["Calendar", "Calculator"])
    }

    @Test func withinOneMatchQualityPicksComeFirst() {
        let apps = [makeApplication("Calculator"), makeApplication("Calendar")]
        #expect(orderedNames(query: "ca", apps, scores: [0, 9], prioritizedIdentities: [apps[0]]) == ["Calculator", "Calendar"])
    }
}
