import AppKit
import TakeOffCore

/// Decoded app icons, loaded one at a time in the background.
///
/// Asking never decodes: a miss returns the generic icon and jumps the queue. An idle cache runs no task.
///
/// A dictionary, not `NSCache`, so eviction is predictable: least recently requested first, and only to make room
/// for an icon someone asked for (`prepare` never evicts). A failed load named by `prepare` is retried once.
@MainActor
final class IconCache {
    /// Pixels per side, for Retina.
    nonisolated static let decodedPixelLength = 256
    /// Points per side of the images handed out.
    nonisolated static let displayPointLength: CGFloat = 128
    nonisolated static let defaultByteLimit = 24 * 1024 * 1024
    private nonisolated static let bytesPerPixel = 4
    private nonisolated static let expectedIconByteCount = decodedPixelLength * decodedPixelLength * bytesPerPixel

    /// The result of a background load.
    private enum LoadOutcome: Sendable {
        case unchanged
        case decoded(CGImage, IconStamp)
    }

    private struct StoredIcon {
        let image: NSImage
        let byteCount: Int
        let stamp: IconStamp
        /// 0 until requested; higher is more recent.
        var lastRequestOrder: Int
    }

    private struct InFlightDecode {
        let identity: ApplicationIdentity
        var isOnDemand: Bool
        var isDiscarded = false
        /// `prepare` named it mid-load, so a failure is retried once.
        var isNamedByPrepare = false
    }

    /// Called once per newly stored icon. Redraw just that one; it never means "redraw everything".
    var onIconReady: ((ApplicationIdentity) -> Void)?

    private let decoder: IconDecoder
    private let byteLimit: Int
    private let genericIcon: NSImage
    private var icons: [ApplicationIdentity: StoredIcon] = [:]
    private var storedByteCount = 0
    private var requestCount = 0
    private var queue = IconLoadQueue()
    private var inFlight: InFlightDecode?
    private var failedIdentities: Set<ApplicationIdentity> = []
    private var refusedIdentities: Set<ApplicationIdentity> = []
    private var drainTask: Task<Void, Never>?
    /// The last list given to `prepare`, kept so it can be prepared again after `releaseIcons`.
    private var lastPreparedApplications: [InstalledApplication] = []
    private var isReleased = false

    /// Whether a decode is queued or running.
    var isBusy: Bool { drainTask != nil }

    /// Holds at most `byteLimit` bytes of decoded icons.
    init(decoder: IconDecoder = .system, byteLimit: Int = IconCache.defaultByteLimit) {
        self.decoder = decoder
        self.byteLimit = byteLimit
        let generic = NSWorkspace.shared.icon(for: .applicationBundle)
        generic.size = NSSize(width: Self.displayPointLength, height: Self.displayPointLength)
        self.genericIcon = generic
    }

    /// The icon, or the generic one until it's ready. Never blocks.
    /// Asking protects the icon from eviction and queues a miss first. Failed icons stay generic until the next `prepare`.
    func icon(for identity: ApplicationIdentity) -> NSImage {
        requestCount += 1
        if var stored = icons[identity] {
            stored.lastRequestOrder = requestCount
            icons[identity] = stored
            return stored.image
        }
        guard !failedIdentities.contains(identity), !refusedIdentities.contains(identity) else { return genericIcon }
        if inFlight?.identity == identity {
            // Already loading (maybe for an app just unlisted): keep the result since someone wants it.
            inFlight?.isDiscarded = false
            inFlight?.isOnDemand = true
        }
        enqueueOnDemand(identity)
        return genericIcon
    }

    /// Queues icons for `applications` in order, as many new ones as fit. Held icons are re-checked against disk,
    /// unlisted apps' icons are dropped, and past failures get another try.
    func prepare(_ applications: [InstalledApplication]) {
        lastPreparedApplications = applications
        isReleased = false
        let identities = Self.uniqueIdentities(of: applications)
        let wantedIdentities = Set(identities)
        forgetIcons(notIn: wantedIdentities)
        updateInFlightLoad(wantedIdentities: wantedIdentities)
        // Emptied first so the old prepared items don't count against the byte limit.
        queue.replacePrepared(with: [])
        queue.replacePrepared(with: identitiesThatFit(identities))
        startDrainingIfNeeded()
    }

    /// Drops every decoded icon and stops preparing more, to give memory back under pressure. Icons asked for
    /// meanwhile load on demand; icons already asked for and still loading are kept. Call
    /// `prepareAgainIfReleased` when icons are about to be shown.
    func releaseIcons() {
        for identity in Array(icons.keys) { removeIcon(for: identity) }
        queue.replacePrepared(with: [])
        if inFlight?.isOnDemand == false { inFlight?.isDiscarded = true }
        isReleased = true
    }

    /// After `releaseIcons`, prepares the last list again so icons are ready ahead of use; otherwise does nothing.
    func prepareAgainIfReleased() {
        guard isReleased else { return }
        prepare(lastPreparedApplications)
    }

    /// Returns when decoding is done. For tests.
    func waitUntilIdle() async {
        await drainTask?.value
    }

    /// Whether the icon is held. For tests.
    func holdsIcon(for identity: ApplicationIdentity) -> Bool { icons[identity] != nil }

    // MARK: Queueing

    private static func uniqueIdentities(of applications: [InstalledApplication]) -> [ApplicationIdentity] {
        var seenIdentities: Set<ApplicationIdentity> = []
        return applications.map(\.identity).filter { seenIdentities.insert($0).inserted }
    }

    /// Drops icons of apps no longer listed, and forgives past failures.
    private func forgetIcons(notIn wantedIdentities: Set<ApplicationIdentity>) {
        for identity in Array(icons.keys) where !wantedIdentities.contains(identity) { removeIcon(for: identity) }
        failedIdentities.removeAll()
        refusedIdentities.removeAll()
    }

    private func updateInFlightLoad(wantedIdentities: Set<ApplicationIdentity>) {
        guard let running = inFlight else { return }
        let isWanted = wantedIdentities.contains(running.identity)
        // Discard the running load if its app is no longer listed and nobody asked for it.
        inFlight?.isDiscarded = !running.isOnDemand && !isWanted
        // Failures were just forgiven, so a failure now should retry rather than be recorded.
        if isWanted { inFlight?.isNamedByPrepare = true }
    }

    /// The identities to queue, in order: held icons (to re-check) and as many new ones as fit in the byte limit.
    private func identitiesThatFit(_ identities: [ApplicationIdentity]) -> [ApplicationIdentity] {
        var reservedByteCount = reservedByteCount()
        var isFull = false
        var fittingIdentities: [ApplicationIdentity] = []
        for identity in identities where identity != inFlight?.identity && !queue.containsOnDemand(identity) {
            if icons[identity] == nil {
                guard !isFull, reservedByteCount + Self.expectedIconByteCount <= byteLimit else {
                    isFull = true
                    continue
                }
                reservedByteCount += Self.expectedIconByteCount
            }
            fittingIdentities.append(identity)
        }
        return fittingIdentities
    }

    /// Bytes held plus the expected size of new icons queued or loading.
    private func reservedByteCount() -> Int {
        var queuedIdentities = queue.identities
        if let running = inFlight { queuedIdentities.append(running.identity) }
        let newIconCount = queuedIdentities.filter { icons[$0] == nil }.count
        return storedByteCount + newIconCount * Self.expectedIconByteCount
    }

    private func enqueueOnDemand(_ identity: ApplicationIdentity) {
        guard identity != inFlight?.identity, !queue.containsOnDemand(identity) else { return }
        queue.enqueueOnDemand(identity)
        // A request wins: drop prepared items from the back until it fits.
        while reservedByteCount() > byteLimit, queue.hasPreparedIdentities { queue.removeLastPrepared() }
        startDrainingIfNeeded()
    }

    private func startDrainingIfNeeded() {
        guard drainTask == nil, !queue.isEmpty else { return }
        drainTask = Task(priority: .utility) { [weak self] in
            await self?.drain()
        }
    }

    /// Loads the queue one by one, then ends.
    private func drain() async {
        while let next = queue.removeNext() {
            inFlight = InFlightDecode(identity: next.identity, isOnDemand: next.isOnDemand)
            await loadAndStore(next.identity)
            inFlight = nil
        }
        drainTask = nil
    }

    // MARK: Loading and storing

    private func loadAndStore(_ identity: ApplicationIdentity) async {
        let outcome: LoadOutcome
        do {
            outcome = try await Self.load(path: identity.path, heldStamp: icons[identity]?.stamp, using: decoder)
        } catch {
            handleLoadFailure(of: identity)
            return
        }
        guard inFlight?.isDiscarded != true else { return }
        handle(outcome, for: identity)
    }

    /// Icons are decoration: keep what's shown; the next `prepare` retries.
    private func handleLoadFailure(of identity: ApplicationIdentity) {
        guard inFlight?.isDiscarded != true else { return }
        if let running = inFlight, running.isNamedByPrepare {
            // Once only: the retry starts unmarked, so a second failure is recorded.
            queue.requeue(identity, isOnDemand: running.isOnDemand)
            return
        }
        failedIdentities.insert(identity)
    }

    private func handle(_ outcome: LoadOutcome, for identity: ApplicationIdentity) {
        switch outcome {
        case .unchanged:
            // The held icon was evicted during the check, so load it again from scratch.
            if icons[identity] == nil { queue.requeue(identity, isOnDemand: inFlight?.isOnDemand ?? false) }
        case .decoded(let image, let stamp):
            store(image, stamp: stamp, for: identity, isOnDemand: inFlight?.isOnDemand ?? false)
        }
    }

    private func store(_ image: CGImage, stamp: IconStamp, for identity: ApplicationIdentity, isOnDemand: Bool) {
        let byteCount = image.bytesPerRow * image.height
        guard byteCount <= byteLimit else {
            refusedIdentities.insert(identity)
            return
        }
        let replacedByteCount = icons[identity]?.byteCount ?? 0
        if storedByteCount - replacedByteCount + byteCount > byteLimit {
            // Only a requested icon may evict others.
            guard isOnDemand else { return }
            evictLeastRecentlyRequested(until: byteCount - replacedByteCount, fitsBesides: identity)
        }
        let previousOrder = icons[identity]?.lastRequestOrder ?? 0
        if replacedByteCount > 0 { removeIcon(for: identity) }
        requestCount += isOnDemand ? 1 : 0
        let order = isOnDemand ? requestCount : previousOrder
        icons[identity] = StoredIcon(
            image: NSImage(cgImage: image, size: NSSize(width: Self.displayPointLength, height: Self.displayPointLength)),
            byteCount: byteCount, stamp: stamp, lastRequestOrder: order)
        storedByteCount += byteCount
        onIconReady?(identity)
    }

    private func evictLeastRecentlyRequested(until additionalByteCount: Int, fitsBesides keptIdentity: ApplicationIdentity) {
        let victims = icons
            .filter { $0.key != keptIdentity }
            .sorted { ($0.value.lastRequestOrder, $0.key.path) < ($1.value.lastRequestOrder, $1.key.path) }
        for (identity, _) in victims {
            guard storedByteCount + additionalByteCount > byteLimit else { return }
            removeIcon(for: identity)
        }
    }

    private func removeIcon(for identity: ApplicationIdentity) {
        guard let removed = icons.removeValue(forKey: identity) else { return }
        storedByteCount -= removed.byteCount
    }

    /// Decodes only if the stamp changed. Off the main actor; one load at a time, so it ties up one pool thread.
    @concurrent
    private static func load(path: String, heldStamp: IconStamp?, using decoder: IconDecoder) async throws -> LoadOutcome {
        let stamp = try decoder.readStamp(path)
        if stamp == heldStamp { return .unchanged }
        return .decoded(try decoder.decode(path), stamp)
    }
}
