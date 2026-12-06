import TakeOffCore

/// Translates view events into changes of one summon's session, and session changes into view updates.
@MainActor
final class LauncherPresenter {
    /// Called with what to show when the panel must appear.
    var onShow: ((LauncherContent) -> Void)?
    /// Called with what to show when the open panel must change.
    var onUpdate: ((LauncherContent, _ isAnimated: Bool) -> Void)?
    /// Called when the panel must disappear at once.
    var onHide: (() -> Void)?
    /// Called when the typed text is cleared by the presenter, so the search field can empty itself.
    var onQueryCleared: (() -> Void)?
    /// Called after `dismiss()` when the dismissal came from a click outside the launcher, so an owner holding
    /// something open beside the launcher can close it too.
    var onOutsideClickDismissal: (() -> Void)?

    /// Tells which of the installed applications the user ranks first; read whenever a session is built.
    var prioritizedIdentities: ([InstalledApplication]) -> [ApplicationIdentity] = { _ in [] }

    /// Whether a summon is in progress.
    private(set) var isOpen = false

    private let service: LaunchService
    private let catalog: CatalogMonitor
    private let problems: ProblemReporter
    private let outsideClicks: OutsideClickMonitor

    /// Nil when closed and while there is no application list to choose from.
    private var session: LauncherSession?
    /// Kept apart from the session because text can be typed before there is one.
    private var typedText = ""
    private var hasUnsavedHistory = false
    private var latestLaunch: Task<Void, Never>?

    /// Creates a closed presenter.
    init(service: LaunchService, catalog: CatalogMonitor, problems: ProblemReporter, outsideClicks: OutsideClickMonitor) {
        self.service = service
        self.catalog = catalog
        self.problems = problems
        self.outsideClicks = outsideClicks
    }

    // MARK: Opening and closing

    /// Summons the launcher, or dismisses it when it is open.
    func toggle() {
        if isOpen {
            dismiss()
            return
        }
        isOpen = true
        typedText = ""
        session = makeSession()
        outsideClicks.start { [weak self] in
            self?.dismiss()
            self?.onOutsideClickDismissal?()
        }
        onShow?(content)
    }

    /// Escape: clears the typed text when there is some, and only otherwise dismisses.
    func cancel() {
        guard isOpen else { return }
        if typedText.isEmpty {
            dismiss()
            return
        }
        clearQuery()
    }

    /// Empties the search text and shows the full list centered; the launcher stays open.
    func clearQuery() {
        guard isOpen else { return }
        typedText = ""
        onQueryCleared?()
        guard session != nil else { return }
        session?.updateQuery("")
        onUpdate?(content, false)
    }

    /// Hides the launcher without opening anything; does nothing when it is closed.
    func dismiss() {
        guard isOpen else { return }
        // Closed before the panel hides, because hiding it reports loss of key status, which dismisses again.
        isOpen = false
        session = nil
        outsideClicks.stop()
        onHide?()
    }

    /// Opens the selected application; does nothing when there is none.
    func openSelected() {
        guard let application = session?.selectedApplication else { return }
        open(application)
    }

    /// Hides the launcher, then opens `application`; does nothing when the launcher is closed.
    func open(_ application: InstalledApplication) {
        guard isOpen else { return }
        dismiss()
        latestLaunch = Task { await launch(application) }
    }

    /// Test seam: returns once the latest launch has finished, so a test can see its outcome.
    func waitUntilLaunchFinishes() async {
        await latestLaunch?.value
    }

    // MARK: Changing the open launcher

    /// Shows the outcome of a finished scan, but only in place of a message that there is no list.
    ///
    /// A list already on screen stays as it is, so nothing moves under the user's hands.
    func catalogDidChange() {
        guard isOpen, session == nil else { return }
        session = makeSession()
        onUpdate?(content, false)
    }

    /// Re-ranks the list on screen after the user's top apps changed, keeping the typed text.
    ///
    /// With no list there is nothing to re-rank; `catalogDidChange` builds it when the scan finishes.
    func rankingDidChange() {
        guard isOpen, session != nil else { return }
        session = makeSession()
        onUpdate?(content, false)
    }

    /// Moves one item; `direction` is -1 or +1.
    func step(_ direction: Int) {
        move(isAnimated: true) { $0.step(direction) }
    }

    /// Filters by `text`; remembered when there is no list yet.
    func updateQuery(_ text: String) {
        guard isOpen else { return }
        typedText = text
        guard session != nil else { return }
        session?.updateQuery(text)
        onUpdate?(content, false)
    }

    /// Marks the start of a swipe, so its momentum counts.
    func gestureBegan() {
        move(isAnimated: false) { $0.gestureBegan() }
    }

    /// Moves the carousel continuously; positive points advance.
    func scrolled(byPoints points: Double) {
        move(isAnimated: false) { try $0.scrolled(byPoints: points) }
    }

    /// Moves the carousel by a swipe's momentum; positive points advance.
    func momentumScrolled(byPoints points: Double) {
        move(isAnimated: false) { try $0.momentumScrolled(byPoints: points) }
    }

    /// Snaps to the nearest item.
    func settle() {
        move(isAnimated: true) { $0.settle() }
    }

    private func move(isAnimated: Bool, _ change: (inout LauncherSession) throws -> Void) {
        guard var changedSession = session else { return }
        let previousPosition = changedSession.motion.position
        do {
            try change(&changedSession)
        } catch {
            problems.report(
                .internalFault, message: "TakeOff received a movement it could not use (\(error)). Close the panel and try again.", isAlert: true)
            return
        }
        session = changedSession
        guard changedSession.motion.position != previousPosition else { return }
        onUpdate?(content, isAnimated)
    }

    // MARK: Content

    private var content: LauncherContent {
        if let session { return session.layout.applications.isEmpty ? .noMatches : .carousel(session) }
        switch catalog.state {
        case .loading: return .loading
        case .failed: return .catalogFailed
        case .ready: return .noApplications
        }
    }

    private func makeSession() -> LauncherSession? {
        guard case .ready(let snapshot) = catalog.state, !snapshot.applications.isEmpty else { return nil }
        var session = LauncherSession(
            applications: snapshot.applications, scores: service.scores(for: snapshot.applications),
            prioritizedIdentities: prioritizedIdentities(snapshot.applications))
        if !typedText.isEmpty { session.updateQuery(typedText) }
        return session
    }

    // MARK: Launching

    private func launch(_ application: InstalledApplication) async {
        do {
            try await service.launch(application)
            problems.resolve(.launch)
            resolveUnsavedHistory()
        } catch LaunchError.applicationMissing(let name) {
            problems.report(
                .launch, message: "“\(name)” is no longer where TakeOff found it. The app list is being rescanned; try again in a moment.",
                isAlert: true)
            catalog.rescan()
        } catch LaunchError.launchRejected(let name, let reason) {
            problems.report(.launch, message: "macOS did not open “\(name)”. \(reason) Try opening it from Finder.", isAlert: true)
        } catch let error as HistoryError {
            // History is saved only after the app opened, so an earlier launch problem is over.
            problems.resolve(.launch)
            problems.report(.history, message: HistoryProblemMessage.text(for: error), isAlert: !hasUnsavedHistory)
            hasUnsavedHistory = true
        } catch {
            problems.report(
                .internalFault, message: "Something unexpected happened while opening “\(application.name)” (\(error)). Try again.", isAlert: true)
        }
    }

    /// Only a save that failed here is resolved by a save that succeeds; what loading reported stays reported.
    private func resolveUnsavedHistory() {
        guard hasUnsavedHistory else { return }
        hasUnsavedHistory = false
        problems.resolve(.history)
    }
}
