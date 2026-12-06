import TakeOffCore

/// Turns view events into session changes, and session changes into view updates.
@MainActor
final class LauncherPresenter {
    /// Show the panel with this content.
    var onShow: ((LauncherContent) -> Void)?
    /// Update the open panel.
    var onUpdate: ((LauncherContent, _ isAnimated: Bool) -> Void)?
    /// Hide the panel now.
    var onHide: (() -> Void)?
    /// Empty the search field.
    var onQueryCleared: (() -> Void)?
    /// Called after a click outside dismissed the launcher, so windows held with it can close too.
    var onOutsideClickDismissal: (() -> Void)?

    /// The user's top apps among those installed; read whenever a session is built.
    var prioritizedIdentities: ([InstalledApplication]) -> [ApplicationIdentity] = { _ in [] }

    /// Whether the launcher is open.
    private(set) var isOpen = false

    private let service: LaunchService
    private let catalog: CatalogMonitor
    private let problems: ProblemReporter
    private let outsideClicks: OutsideClickMonitor

    /// Nil when closed or while there's no app list.
    private var session: LauncherSession?
    /// Kept separately because typing can start before the list is ready.
    private var typedText = ""
    private var hasUnsavedHistory = false
    private var latestLaunch: Task<Void, Never>?

    /// Starts closed.
    init(service: LaunchService, catalog: CatalogMonitor, problems: ProblemReporter, outsideClicks: OutsideClickMonitor) {
        self.service = service
        self.catalog = catalog
        self.problems = problems
        self.outsideClicks = outsideClicks
    }

    // MARK: Opening and closing

    /// Opens the launcher, or closes it if open.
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

    /// Esc: clears the text if there is any, otherwise closes.
    func cancel() {
        guard isOpen else { return }
        if typedText.isEmpty {
            dismiss()
            return
        }
        clearQuery()
    }

    /// Clears the text and shows the full list.
    func clearQuery() {
        guard isOpen else { return }
        typedText = ""
        onQueryCleared?()
        refilterSession(by: "")
    }

    /// Closes without opening anything.
    func dismiss() {
        guard isOpen else { return }
        // Mark closed first: hiding loses focus, which would dismiss again.
        isOpen = false
        session = nil
        outsideClicks.stop()
        onHide?()
    }

    /// Opens the selected app, if any.
    func openSelected() {
        guard let application = session?.selectedApplication else { return }
        open(application)
    }

    /// Closes the launcher, then opens `application`.
    func open(_ application: InstalledApplication) {
        guard isOpen else { return }
        dismiss()
        latestLaunch = Task { await launch(application) }
    }

    /// Returns when the latest launch finishes. For tests.
    func waitUntilLaunchFinishes() async {
        await latestLaunch?.value
    }

    // MARK: Changing the open launcher

    /// Shows a finished scan, but only in place of a "no list" message, so nothing moves under the user.
    func catalogDidChange() {
        guard isOpen, session == nil else { return }
        rebuildSession()
    }

    /// Re-ranks the list after the top apps changed, keeping the typed text.
    func rankingDidChange() {
        guard isOpen, session != nil else { return }
        rebuildSession()
    }

    /// Moves one item (-1 or +1).
    func step(_ direction: Int) {
        move(isAnimated: true) { $0.step(direction) }
    }

    /// Filters by `text`, or remembers it until the list is ready.
    func updateQuery(_ text: String) {
        guard isOpen else { return }
        typedText = text
        refilterSession(by: text)
    }

    /// A swipe started, so its momentum counts.
    func gestureBegan() {
        move(isAnimated: false) { $0.gestureBegan() }
    }

    /// Scrolls; positive advances.
    func scrolled(byPoints points: Double) {
        move(isAnimated: false) { try $0.scrolled(byPoints: points) }
    }

    /// Scrolls by momentum; positive advances.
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
            problems.report(.internalFault, message: UserText.Launcher.unusableMovement(error), isAlert: true)
            return
        }
        session = changedSession
        guard changedSession.motion.position != previousPosition else { return }
        showContent(isAnimated: isAnimated)
    }

    private func refilterSession(by text: String) {
        guard session != nil else { return }
        session?.updateQuery(text)
        showContent()
    }

    private func rebuildSession() {
        session = makeSession()
        showContent()
    }

    private func showContent(isAnimated: Bool = false) {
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
            problems.report(.launch, message: UserText.Launch.applicationMissing(name), isAlert: true)
            catalog.rescan()
        } catch LaunchError.launchRejected(let name, let reason) {
            problems.report(.launch, message: UserText.Launch.launchRejected(name, reason: reason), isAlert: true)
        } catch let error as HistoryError {
            // Saving happens after opening, so the launch itself worked.
            problems.resolve(.launch)
            reportUnsavedHistory(error)
        } catch {
            problems.report(.internalFault, message: UserText.Launch.unexpected(application.name, error: error), isAlert: true)
        }
    }

    // Alerts only on the first failed save in a row.
    private func reportUnsavedHistory(_ error: HistoryError) {
        problems.report(.history, message: UserText.History.problem(for: error), isAlert: !hasUnsavedHistory)
        hasUnsavedHistory = true
    }

    // A good save clears only a failed save; a load problem stays reported.
    private func resolveUnsavedHistory() {
        guard hasUnsavedHistory else { return }
        hasUnsavedHistory = false
        problems.resolve(.history)
    }
}
