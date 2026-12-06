import Testing
@testable import TakeOff

@MainActor
struct ProblemReporterTests {
    private final class AlertLog {
        var messages: [String] = []
    }

    private func makeReporter(_ log: AlertLog) -> ProblemReporter {
        ProblemReporter(presentAlert: { log.messages.append($0) })
    }

    @Test func alertReportShowsTheAlertAndStoresTheMessage() {
        let log = AlertLog()
        let reporter = makeReporter(log)
        reporter.report(.shortcut, message: "Shortcut failed", isAlert: true)
        #expect(log.messages == ["Shortcut failed"])
        #expect(reporter.messages == [.shortcut: "Shortcut failed"])
    }

    @Test func quietReportStoresTheMessageWithoutAnAlert() {
        let log = AlertLog()
        let reporter = makeReporter(log)
        reporter.report(.malformedBundles, message: "Odd bundle", isAlert: false)
        #expect(log.messages.isEmpty)
        #expect(reporter.messages[.malformedBundles] == "Odd bundle")
    }

    @Test func reportReplacesTheMessageOfThatKindOnly() {
        let reporter = makeReporter(AlertLog())
        reporter.report(.catalog, message: "first", isAlert: false)
        reporter.report(.history, message: "other", isAlert: false)
        reporter.report(.catalog, message: "second", isAlert: false)
        #expect(reporter.messages == [.catalog: "second", .history: "other"])
    }

    @Test func resolveRemovesOnlyThatKind() {
        let reporter = makeReporter(AlertLog())
        reporter.report(.catalog, message: "a", isAlert: false)
        reporter.report(.launch, message: "b", isAlert: false)
        reporter.resolve(.catalog)
        #expect(reporter.messages == [.launch: "b"])
    }

    @Test func resolvingAnUnreportedProblemChangesNothing() {
        let reporter = makeReporter(AlertLog())
        reporter.resolve(.internalFault)
        #expect(reporter.messages.isEmpty)
    }
}
