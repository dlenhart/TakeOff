import Testing
@testable import TakeOffCore

private func afterTypingThenMomentum(points: Double) -> LauncherSession {
    var session = makeSession()
    session.updateQuery("")
    try! session.momentumScrolled(byPoints: points)
    return session
}

private func afterTab(query: String) -> LauncherSession {
    var session = makeSession(query: query)
    session.step(1)
    return session
}

@Suite struct LauncherSessionTests {
    @Test func prioritizedSurvivesAQueryChange() {
        let applications = ["A", "B", "C"].map { makeApplication($0) }
        var session = LauncherSession(
            applications: applications,
            scores: [applications[0].identity: 5],
            prioritizedIdentities: [applications[2].identity]
        )
        session.updateQuery("x")
        session.updateQuery("")
        #expect(session.layout.applications.first == applications[2])
    }

    @Test func blankQueryLaysOutLikeEmptyQuery() {
        #expect(makeSession(query: "   ").layout == makeSession(query: "").layout)
        #expect(makeSession(query: " \n\t").layout == makeSession(query: "").layout)
    }

    @Test func typingDropsPriorMomentum() {
        #expect(afterTypingThenMomentum(points: 900).motion.position == 0)
    }

    @Test func noMatchLeavesNothingSelected() {
        #expect(afterTab(query: "zz").selectedApplication == nil)
    }

    @Test func initialLayoutIsRankedAndArrangedUnfiltered() {
        let session = makeSession()
        let applications = (0..<12).map { makeApplication("App\($0)") }
        let expected = SlotArrangement.arrange(applications, isFiltered: false)
        #expect(session.layout == expected)
        #expect(session.query == "")
        #expect(session.motion.position == 0)
    }

    @Test func nonBlankQueryArrangesAsFiltered() {
        // Filtered keeps rank order; unfiltered would alternate around the center.
        let session = makeSession(query: "App")
        #expect(session.layout.applications.map(\.name) == (0..<12).map { "App\($0)" })
    }

    @Test func queryIsStoredRaw() {
        #expect(makeSession(query: "  App1 ").query == "  App1 ")
    }

    @Test func updateQueryRestartsMotionAtZero() {
        var session = makeSession()
        try! session.scrolled(byPoints: 270)
        session.updateQuery("App")
        #expect(session.motion.position == 0)
        #expect(session.selectedApplication?.name == "App0")
    }

    @Test func updateQueryKeepsOriginalScoresAndApplications() {
        var session = makeSession()
        session.updateQuery("zz")
        session.updateQuery("")
        #expect(session.layout == makeSession().layout)
    }

    @Test func newSessionIgnoresMomentumUntilGestureBegins() {
        var session = makeSession()
        try! session.momentumScrolled(byPoints: 900)
        #expect(session.motion.position == 0)
        session.gestureBegan()
        try! session.momentumScrolled(byPoints: 90)
        #expect(session.motion.position == 1)
    }

    @Test func forwardingMethodsDriveMotion() throws {
        var session = makeSession()
        try session.scrolled(byPoints: 135)
        #expect(session.motion.position == 1.5)
        session.settle()
        #expect(session.motion.position == 2)
        session.step(1)
        #expect(session.motion.position == 3)
        // step ignores momentum, so only gestureBegan lets it through.
        try session.momentumScrolled(byPoints: 90)
        #expect(session.motion.position == 3)
        session.gestureBegan()
        try session.momentumScrolled(byPoints: 90)
        #expect(session.motion.position == 4)
    }

    @Test func forwardedScrollsThrowOnNonFiniteDelta() {
        var session = makeSession()
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try session.scrolled(byPoints: .nan) }
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try session.momentumScrolled(byPoints: .infinity) }
        #expect(session.motion.position == 0)
    }
}
