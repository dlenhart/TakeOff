import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct LauncherPresenterTests {
    private let applications = makeLauncherApplications(12)

    // MARK: Opening and closing

    @Test func summoningShowsTheCarouselAndWatchesForOutsideClicks() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        #expect(!fixture.presenter.isOpen)
        #expect(!fixture.isMonitoringClicks)
        fixture.presenter.toggle()
        #expect(fixture.presenter.isOpen)
        #expect(fixture.isMonitoringClicks)
        let noScores = Dictionary(uniqueKeysWithValues: applications.map { ($0.identity, 0.0) })
        #expect(fixture.shownSession == LauncherSession(applications: applications, scores: noScores))
        #expect(fixture.shown.count == 1)
    }

    @Test func toggleWhileOpenDismisses() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.toggle()
        #expect(!fixture.presenter.isOpen)
        #expect(!fixture.isMonitoringClicks)
        #expect(fixture.log.events == ["show", "hide"])
        try await fixture.launchSelected()
        #expect(fixture.launcher.openedApplications.isEmpty)
    }

    @Test func outsideClickDismisses() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.clickOutside()
        #expect(!fixture.presenter.isOpen)
        #expect(!fixture.isMonitoringClicks)
        #expect(fixture.log.events == ["show", "hide"])
        #expect(fixture.launcher.openedApplications.isEmpty)
    }

    @Test func outsideClickDismissesThenReportsIt() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        var reportCount = 0
        fixture.presenter.onOutsideClickDismissal = {
            reportCount += 1
            fixture.log.events.append("outsideClickReported")
        }
        fixture.presenter.toggle()
        fixture.clickOutside()
        #expect(!fixture.presenter.isOpen)
        #expect(reportCount == 1)
        #expect(fixture.log.events == ["show", "hide", "outsideClickReported"])
    }

    @Test func escapeDismissalDoesNotReportAnOutsideClick() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        var reportCount = 0
        fixture.presenter.onOutsideClickDismissal = { reportCount += 1 }
        fixture.presenter.toggle()
        fixture.presenter.cancel()
        #expect(!fixture.presenter.isOpen)
        #expect(reportCount == 0)
    }

    /// Hiding the panel costs it key status, which asks the presenter to dismiss again.
    @Test func dismissingWhileHidingOrWhileClosedHidesOnce() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let log = fixture.log
        let presenter = fixture.presenter
        presenter.dismiss()
        presenter.onHide = {
            log.events.append("hide")
            presenter.dismiss()
        }
        presenter.toggle()
        presenter.dismiss()
        presenter.dismiss()
        presenter.onHide = nil
        #expect(log.events == ["show", "hide"])
    }

    @Test func everySummonStartsEmptyAndCentered() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("app")
        fixture.presenter.step(1)
        fixture.presenter.dismiss()
        fixture.presenter.toggle()
        guard case .carousel(let session)? = fixture.shown.last else {
            Issue.record("no carousel was shown")
            return
        }
        #expect(session.query == "")
        #expect(session.motion.position == 0)
        #expect(session.layout.applications.count == 12)
    }

    // MARK: Launching

    @Test func hidesBeforeTheLauncherIsCalled() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.log.events.removeAll()
        fixture.presenter.openSelected()
        #expect(fixture.log.events == ["hide"])
        #expect(!fixture.isMonitoringClicks)
        try await fixture.launchSelected()
        #expect(fixture.log.events == ["hide", "open"])
        #expect(fixture.launcher.openedApplications == [applications[0]])
    }

    @Test func returnTwiceOpensOnce() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.openSelected()
        fixture.presenter.openSelected()
        try await fixture.launchSelected()
        #expect(fixture.launcher.openedApplications.count == 1)
        let saved = try #require(fixture.repository.savedHistories.last)
        #expect(Array(saved.counts(for: applications[0].identity).values) == [1])
    }

    @Test func openingAnIconOpensThatApplicationOnceAndOnlyWhileOpen() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.open(applications[5])
        fixture.presenter.toggle()
        fixture.presenter.open(applications[3])
        fixture.presenter.open(applications[4])
        try await fixture.launchSelected()
        #expect(fixture.launcher.openedApplications == [applications[3]])
        #expect(fixture.log.events == ["show", "hide", "open"])
    }

    @Test func returnOpensTheItemSteppedTo() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.step(1)
        try await fixture.launchSelected()
        #expect(fixture.launcher.openedApplications == [applications[1]])
    }

    @Test func returnWithNoMatchesDoesNothing() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("zzz")
        #expect(fixture.updates.last?.content == .noMatches)
        try await fixture.launchSelected()
        #expect(fixture.presenter.isOpen)
        #expect(fixture.isMonitoringClicks)
        #expect(fixture.launcher.openedApplications.isEmpty)
        #expect(fixture.log.events == ["show"])
    }

    @Test func returnWhileLoadingDoesNothing() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        #expect(fixture.presenter.isOpen)
        #expect(fixture.launcher.openedApplications.isEmpty)
    }

    @Test func missingApplicationAlertsAndRescans() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.launcher.openError = LaunchError.applicationMissing(name: "App00")
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        #expect(fixture.alerts.count == 1)
        #expect(try #require(fixture.alerts.first).contains("App00"))
        #expect(fixture.problems.messages[.launch] == fixture.alerts.first)
        #expect(fixture.repository.savedHistories.isEmpty)
        try await fixture.finishScan(.success(makeSnapshot(applications)))
        #expect(fixture.source.callCount == 2)
    }

    @Test func rejectedLaunchAlertsWithTheReasonAndDoesNotRescan() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.launcher.openError = LaunchError.launchRejected(name: "App00", reason: "It is damaged.")
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        let alert = try #require(fixture.alerts.first)
        #expect(fixture.alerts.count == 1)
        #expect(alert.contains("App00") && alert.contains("It is damaged."))
        #expect(fixture.problems.messages[.launch] == alert)
        #expect(fixture.source.callCount == 1)

        fixture.launcher.openError = nil
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        #expect(fixture.problems.messages[.launch] == nil)
    }

    @Test func unexpectedLaunchErrorIsAnInternalFault() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.launcher.openError = TestFailure(message: "odd")
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        #expect(fixture.alerts.count == 1)
        #expect(fixture.problems.messages[.internalFault] == fixture.alerts.first)
    }

    @Test func unwritableHistoryAlertsOnceAndStaysUntilASaveSucceeds() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        func launch() async throws {
            fixture.presenter.toggle()
            try await fixture.launchSelected()
        }
        fixture.repository.saveError = HistoryError.unwritable(reason: "first reason")
        try await launch()
        fixture.repository.saveError = HistoryError.unwritable(reason: "second reason")
        try await launch()
        #expect(fixture.alerts.count == 1)
        #expect(try #require(fixture.problems.messages[.history]).contains("second reason"))

        fixture.launcher.openError = LaunchError.launchRejected(name: "App00", reason: "no")
        try await launch()
        #expect(fixture.problems.messages[.history] != nil)

        // The app opens but the save fails again: the launch problem is over, the history problem is not.
        fixture.launcher.openError = nil
        try await launch()
        #expect(fixture.problems.messages[.launch] == nil)
        #expect(fixture.problems.messages[.history] != nil)

        fixture.repository.saveError = nil
        try await launch()
        #expect(fixture.problems.messages[.history] == nil)

        fixture.repository.saveError = HistoryError.unwritable(reason: "third reason")
        try await launch()
        #expect(fixture.alerts.filter { $0.contains("reason") }.count == 2)
    }

    @Test func aSuccessfulLaunchLeavesAProblemFromLoadingHistory() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.problems.report(.history, message: "from loading", isAlert: false)
        fixture.presenter.toggle()
        try await fixture.launchSelected()
        #expect(fixture.problems.messages[.history] == "from loading")
    }

    // MARK: Movement

    @Test func stepsAndSnapsAreAnimatedAndScrollingIsNot() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let presenter = fixture.presenter
        presenter.toggle()
        presenter.step(1)
        presenter.gestureBegan()
        presenter.scrolled(byPoints: 99)
        presenter.momentumScrolled(byPoints: 99)
        presenter.settle()
        presenter.updateQuery("app")
        #expect(fixture.updates.map(\.isAnimated) == [true, false, false, true, false])
        let positions = fixture.updates.map { update -> Double? in
            guard case .carousel(let session) = update.content else { return nil }
            return session.motion.position
        }
        #expect(positions == [1, 2.1, 3.2, 3, 0])
    }

    @Test func eventsThatMoveNothingAreNotSentToThePanel() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.gestureBegan()
        fixture.presenter.settle()
        #expect(fixture.updates.isEmpty)
    }

    @Test func momentumIsIgnoredAfterAStepUntilTheNextGesture() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let presenter = fixture.presenter
        presenter.toggle()
        presenter.gestureBegan()
        presenter.step(1)
        presenter.momentumScrolled(byPoints: 90)
        #expect(fixture.shownSession?.motion.position == 1)
        presenter.gestureBegan()
        presenter.momentumScrolled(byPoints: 90)
        #expect(fixture.shownSession?.motion.position == 2)
    }

    @Test func aQueryOfOnlySpacesShowsEveryApplicationAsAnEmptyQueryDoes() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        let emptyQueryLayout = try #require(fixture.shownSession).layout
        fixture.presenter.updateQuery("   ")
        let spacesSession = try #require(fixture.shownSession)
        #expect(spacesSession.layout == emptyQueryLayout)
        #expect(spacesSession.layout.applications.count == 12)
    }

    @Test func typingDuringMomentumLeavesTheNewResultsWhereTheyAre() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let presenter = fixture.presenter
        presenter.toggle()
        presenter.gestureBegan()
        presenter.scrolled(byPoints: 99)
        presenter.momentumScrolled(byPoints: 99)
        presenter.updateQuery("app")
        presenter.momentumScrolled(byPoints: 900)
        #expect(fixture.shownSession?.motion.position == 0)
        #expect(fixture.shownSession?.query == "app")
    }

    @Test func tabWithNoMatchesSendsNoUpdateAndKeepsThePanelOpen() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("zzz")
        #expect(fixture.updates.map(\.content) == [.noMatches])
        fixture.presenter.step(1)
        fixture.presenter.step(-1)
        #expect(fixture.updates.map(\.content) == [.noMatches])
        #expect(fixture.presenter.isOpen)
    }

    @Test func escapeWithTextClearsItAndStaysOpen() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let presenter = fixture.presenter
        var clearedCount = 0
        presenter.onQueryCleared = { clearedCount += 1 }
        presenter.toggle()
        presenter.updateQuery("app01")
        presenter.cancel()
        #expect(presenter.isOpen)
        #expect(clearedCount == 1)
        #expect(fixture.shownSession?.query == "")
        #expect(fixture.shownSession?.layout.applications.count == 12)
        presenter.cancel()
        #expect(!presenter.isOpen)
        #expect(fixture.log.events == ["show", "hide"])
    }

    @Test func escapeWithEmptyTextDismisses() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.cancel()
        #expect(!fixture.presenter.isOpen)
        #expect(fixture.log.events == ["show", "hide"])
    }

    @Test func clearingResetsToTheUnfilteredLayoutAtPositionZero() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        let fullLayout = try #require(fixture.shownSession).layout
        fixture.presenter.updateQuery("app")
        fixture.presenter.step(1)
        fixture.presenter.clearQuery()
        let session = try #require(fixture.shownSession)
        #expect(session.layout == fullLayout)
        #expect(session.motion.position == 0)
        #expect(session.query == "")
        #expect(fixture.presenter.isOpen)
    }

    @Test func clearingWhileLoadingForgetsTheTypedText() throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("abc")
        fixture.presenter.clearQuery()
        fixture.presenter.cancel()
        #expect(!fixture.presenter.isOpen)
    }

    @Test func nonFiniteMovementIsReportedAndChangesNothing() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.scrolled(byPoints: .nan)
        #expect(fixture.alerts.count == 1)
        #expect(fixture.problems.messages[.internalFault] == fixture.alerts.first)
        fixture.presenter.momentumScrolled(byPoints: .infinity)
        #expect(fixture.alerts.count == 2)
        #expect(fixture.updates.isEmpty)
    }

    @Test func nothingChangesWhileClosed() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let presenter = fixture.presenter
        presenter.toggle()
        presenter.dismiss()
        presenter.step(1)
        presenter.gestureBegan()
        presenter.scrolled(byPoints: 90)
        presenter.momentumScrolled(byPoints: 90)
        presenter.settle()
        presenter.updateQuery("app")
        presenter.catalogDidChange()
        #expect(fixture.updates.isEmpty)
        presenter.toggle()
        #expect(fixture.shownSession?.query == "")
    }

    // MARK: Scans finishing while open

    @Test func loadingCatalogShowsLoading() throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        #expect(fixture.shown == [.loading])
    }

    @Test func catalogChangeWhileOpenDoesNotReorder() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        try await fixture.scan(.success(makeSnapshot(makeLauncherApplications(20))))
        #expect(fixture.updates.isEmpty)
        fixture.presenter.step(1)
        #expect(fixture.shownSession?.layout.applications.count == 12)
    }

    @Test func aFailedScanLeavesAShownCarousel() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        try await fixture.scan(.failure(CatalogError.unavailable))
        #expect(fixture.updates.isEmpty)
        #expect(fixture.presenter.isOpen)
    }

    @Test func noMatchesStaysFrozenWhenAScanFinishes() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("new")
        try await fixture.scan(.success(makeSnapshot([makeLauncherApplication("New")])))
        #expect(fixture.updates.map(\.content) == [.noMatches])
    }

    @Test func loadingBecomesACarouselThatKeepsTypedText() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("app03")
        #expect(fixture.updates.isEmpty)
        try await fixture.scan(.success(makeSnapshot(applications)))
        #expect(fixture.updates.count == 1)
        #expect(fixture.updates.first?.isAnimated == false)
        let session = try #require(fixture.shownSession)
        #expect(session.query == "app03")
        #expect(session.layout.applications == [applications[3]])
    }

    @Test func loadingWithTypedTextThatMatchesNothingBecomesNoMatches() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("zzz")
        try await fixture.scan(.success(makeSnapshot(applications)))
        #expect(fixture.updates.map(\.content) == [.noMatches])
    }

    @Test func loadingBecomesNoApplications() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        try await fixture.scan(.success(makeSnapshot([])))
        #expect(fixture.updates.map(\.content) == [.noApplications])
    }

    @Test func loadingBecomesCatalogFailed() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        try await fixture.scan(.failure(CatalogError.unavailable))
        #expect(fixture.updates.map(\.content) == [.catalogFailed])
    }

    @Test func catalogFailedBecomesACarouselThatKeepsTypedText() async throws {
        let fixture = try PresenterFixture()
        try await fixture.scan(.failure(CatalogError.unavailable))
        fixture.presenter.toggle()
        #expect(fixture.shown == [.catalogFailed])
        fixture.presenter.updateQuery("app03")
        try await fixture.scan(.success(makeSnapshot(applications)))
        #expect(fixture.updates.count == 1)
        #expect(fixture.shownSession?.layout.applications == [applications[3]])
    }

    @Test func catalogFailedBecomesNoApplications() async throws {
        let fixture = try PresenterFixture()
        try await fixture.scan(.failure(CatalogError.unavailable))
        fixture.presenter.toggle()
        try await fixture.scan(.success(makeSnapshot([])))
        #expect(fixture.updates.map(\.content) == [.noApplications])
    }

    @Test func catalogFailedStaysFailedWhenTheNextScanFailsToo() async throws {
        let fixture = try PresenterFixture()
        try await fixture.scan(.failure(CatalogError.unavailable))
        fixture.presenter.toggle()
        try await fixture.scan(.failure(CatalogError.unavailable))
        #expect(fixture.updates.map(\.content) == [.catalogFailed])
    }

    @Test func noApplicationsBecomesACarouselThatKeepsTypedText() async throws {
        let fixture = try await PresenterFixture.ready(with: [])
        fixture.presenter.toggle()
        #expect(fixture.shown == [.noApplications])
        fixture.presenter.updateQuery("app03")
        try await fixture.scan(.success(makeSnapshot(applications)))
        #expect(fixture.shownSession?.layout.applications == [applications[3]])
    }

    /// The last good list, though empty, is still what is known.
    @Test func noApplicationsStaysWhenAScanFails() async throws {
        let fixture = try await PresenterFixture.ready(with: [])
        fixture.presenter.toggle()
        try await fixture.scan(.failure(CatalogError.unavailable))
        #expect(fixture.updates.map(\.content) == [.noApplications])
    }

    @Test func textTypedWhileLoadingIsForgottenOnceDismissed() async throws {
        let fixture = try PresenterFixture()
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("app03")
        fixture.presenter.dismiss()
        fixture.presenter.toggle()
        try await fixture.scan(.success(makeSnapshot(applications)))
        #expect(fixture.shownSession?.query == "")
    }

    // MARK: Chosen top apps

    @Test func summonPutsPrioritizedAppsFirst() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        let lowestScoreApplication = try #require(applications.last)
        fixture.presenter.prioritizedIdentities = { _ in [lowestScoreApplication.identity] }
        fixture.presenter.toggle()
        #expect(fixture.shownSession?.layout.applications.first == lowestScoreApplication)
    }

    @Test func rankingChangeReordersTheOpenLauncherAndKeepsTypedText() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.toggle()
        fixture.presenter.updateQuery("a")
        let updateCountBefore = fixture.updates.count
        let promotedApplication = try #require(applications.last)
        #expect(fixture.shownSession?.layout.applications.first != promotedApplication)
        fixture.presenter.prioritizedIdentities = { _ in [promotedApplication.identity] }
        fixture.presenter.rankingDidChange()
        #expect(fixture.updates.count == updateCountBefore + 1)
        #expect(fixture.shownSession?.layout.applications.first == promotedApplication)
        #expect(fixture.shownSession?.query == "a")
    }

    @Test func rankingChangeWhileClosedDoesNothing() async throws {
        let fixture = try await PresenterFixture.ready(with: applications)
        fixture.presenter.prioritizedIdentities = { _ in [] }
        fixture.presenter.rankingDidChange()
        #expect(fixture.updates.isEmpty)
        #expect(fixture.shown.isEmpty)
    }
}
