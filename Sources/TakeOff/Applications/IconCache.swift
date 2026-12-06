import AppKit
import TakeOffCore

/// What an icon was drawn from; a different stamp means the bundle changed and the icon is out of date.
struct IconStamp: Hashable, Sendable {
    let bundleModificationDate: Date?
    let infoPropertyListModificationDate: Date?
}

/// How icons are read from disk. Both steps run off the main actor, so they must not touch UI state.
struct IconDecoder: Sendable {
    /// Reads the stamp of the bundle at a path; throws when the bundle is not there.
    var readStamp: @Sendable (String) throws -> IconStamp
    /// Draws the icon of the bundle at a path.
    var decode: @Sendable (String) throws -> CGImage

    /// The real decoder: modification dates from disk, and the workspace icon drawn at 256 by 256 pixels.
    static let system = IconDecoder(readStamp: readSystemStamp, decode: decodeSystemIcon)

    /// Reads both dates through any links (`stat` follows them), so a link to an app is stamped by the app.
    /// A missing bundle, or a link with nothing at its end, throws; only a missing Info.plist leaves its date out.
    private static func readSystemStamp(path: String) throws -> IconStamp {
        guard let bundleDate = try modificationDate(atPath: path) else { throw CocoaError(.fileReadNoSuchFile) }
        return IconStamp(
            bundleModificationDate: bundleDate,
            infoPropertyListModificationDate: try modificationDate(atPath: path + "/Contents/Info.plist"))
    }

    /// The modification date of what is at `path`, nil when nothing is there; any other failure throws.
    private static func modificationDate(atPath path: String) throws -> Date? {
        var information = stat()
        guard stat(path, &information) == 0 else {
            let code = errno
            if code == ENOENT || code == ENOTDIR { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        let time = information.st_mtimespec
        return Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000)
    }

    private static func decodeSystemIcon(path: String) throws -> CGImage {
        let length = IconCache.decodedPixelLength
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: length, pixelsHigh: length, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32),
            let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap)
        else { throw IconDecodingError.contextUnavailable }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: length, height: length))
        NSGraphicsContext.restoreGraphicsState()

        guard let image = bitmap.cgImage else { throw IconDecodingError.imageUnavailable }
        return image
    }
}

/// Raised by the default decoder when the system gives no usable picture.
enum IconDecodingError: Error, Equatable {
    case imageUnavailable
    case contextUnavailable
}

/// Holds decoded application icons, filled one at a time in the background.
///
/// Asking for an icon never decodes: a miss returns the generic icon and queues that identity ahead of
/// everything else, even when the cache is full. While nothing is queued there is no task, so an idle cache
/// costs nothing.
///
/// Icons live in a dictionary rather than an `NSCache` on purpose: the limit is small and eviction must be
/// deterministic (least recently requested first, only for an icon someone asked for), never at the
/// system's discretion. `prepare` never evicts to make room. An identity is queued again on its own in only two
/// cases, each at most once per cause: a re-check that found its stamp unchanged after the held icon was removed
/// (it is loaded again with nothing held), and a load that failed while `prepare` named its app (retried once;
/// a second failure is recorded, and only a later `prepare` can authorise another try).
@MainActor
final class IconCache {
    /// Edge length in pixels of a decoded icon, drawn for 2x displays.
    nonisolated static let decodedPixelLength = 256
    /// Edge length in points of the images handed out.
    nonisolated static let displayPointLength: CGFloat = 128
    nonisolated static let defaultByteLimit = 24 * 1024 * 1024
    private nonisolated static let bytesPerPixel = 4
    private nonisolated static let expectedIconByteCount = decodedPixelLength * decodedPixelLength * bytesPerPixel

    /// What a background load found.
    private enum LoadOutcome: Sendable {
        case unchanged
        case decoded(CGImage, IconStamp)
    }

    private struct StoredIcon {
        let image: NSImage
        let byteCount: Int
        let stamp: IconStamp
        /// 0 until someone asks for the icon; higher means asked for more recently.
        var lastRequestOrder: Int
    }

    private struct InFlightDecode {
        let identity: ApplicationIdentity
        var isOnDemand: Bool
        var isDiscarded = false
        /// Set when `prepare` named this identity while it loaded; a failure is then retried once, not recorded.
        var isNamedByPrepare = false
    }

    /// Called on the main actor once for each new image that was stored.
    ///
    /// The owner redraws only the named icon, and shows far fewer icons than fit in the cache (the carousel
    /// draws at most nine), so a notification is cheap and never means "redraw everything".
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

    /// Whether any decode is queued or running.
    var isBusy: Bool { drainTask != nil }

    /// Creates a cache that decodes with `decoder` and holds at most `byteLimit` bytes of decoded icons.
    init(decoder: IconDecoder = .system, byteLimit: Int = IconCache.defaultByteLimit) {
        self.decoder = decoder
        self.byteLimit = byteLimit
        let generic = NSWorkspace.shared.icon(for: .applicationBundle)
        generic.size = NSSize(width: Self.displayPointLength, height: Self.displayPointLength)
        self.genericIcon = generic
    }

    /// The decoded icon, or the generic one until decoding finishes; never blocks or decodes.
    ///
    /// Asking counts as a request: it protects a held icon from eviction, and a miss is queued ahead of
    /// everything waiting. The owner redraws only the icon that `onIconReady` names, and shows far fewer
    /// icons than the cache holds. An identity whose decode failed, or whose icon is larger than the whole limit,
    /// stays generic until `prepare` is called again.
    func icon(for identity: ApplicationIdentity) -> NSImage {
        requestCount += 1
        if var stored = icons[identity] {
            stored.lastRequestOrder = requestCount
            icons[identity] = stored
            return stored.image
        }
        guard !failedIdentities.contains(identity), !refusedIdentities.contains(identity) else { return genericIcon }
        if inFlight?.identity == identity {
            // Already being loaded, perhaps for an app that was just unlisted: a request keeps its result.
            inFlight?.isDiscarded = false
            inFlight?.isOnDemand = true
        }
        enqueueOnDemand(identity)
        return genericIcon
    }

    /// Queues icons for `applications` in the given order, as many new ones as fit in the limit.
    ///
    /// Icons already held are queued too, to be checked against the bundle on disk. Icons of applications no
    /// longer listed are dropped, and failed decodes are forgotten so they are tried again.
    func prepare(_ applications: [InstalledApplication]) {
        var identities: [ApplicationIdentity] = []
        var wantedIdentities: Set<ApplicationIdentity> = []
        for application in applications where wantedIdentities.insert(application.identity).inserted {
            identities.append(application.identity)
        }

        for identity in Array(icons.keys) where !wantedIdentities.contains(identity) { removeIcon(for: identity) }
        failedIdentities.removeAll()
        refusedIdentities.removeAll()
        // The result of an unlisted app already being decoded would only be thrown away later; naming it
        // again (or having been asked for it) cancels that.
        if let running = inFlight {
            inFlight?.isDiscarded = !running.isOnDemand && !wantedIdentities.contains(running.identity)
            // The failure sets are cleared above, so a load that is about to fail would otherwise be remembered
            // as a failure that this prepare had just forgiven.
            if wantedIdentities.contains(running.identity) { inFlight?.isNamedByPrepare = true }
        }

        queue.replacePrepared(with: [])
        var reservedByteCount = reservedByteCount()
        var isFull = false
        var preparedIdentities: [ApplicationIdentity] = []
        for identity in identities where identity != inFlight?.identity && !queue.containsOnDemand(identity) {
            let isHeld = icons[identity] != nil
            if !isHeld {
                guard !isFull, reservedByteCount + Self.expectedIconByteCount <= byteLimit else {
                    isFull = true
                    continue
                }
                reservedByteCount += Self.expectedIconByteCount
            }
            preparedIdentities.append(identity)
        }
        queue.replacePrepared(with: preparedIdentities)
        startDrainingIfNeeded()
    }

    /// Returns once nothing is queued or running; tests use it to know decoding has finished.
    func waitUntilIdle() async {
        await drainTask?.value
    }

    /// Whether a decoded icon is held for `identity`; tests use it to see evictions.
    func holdsIcon(for identity: ApplicationIdentity) -> Bool { icons[identity] != nil }

    // MARK: Queueing

    /// Bytes held plus the expected size of every new icon queued or running; held icons are only re-checked.
    private func reservedByteCount() -> Int {
        var queuedIdentities = queue.identities
        if let running = inFlight { queuedIdentities.append(running.identity) }
        let newIconCount = queuedIdentities.filter { icons[$0] == nil }.count
        return storedByteCount + newIconCount * Self.expectedIconByteCount
    }

    private func enqueueOnDemand(_ identity: ApplicationIdentity) {
        guard identity != inFlight?.identity, !queue.containsOnDemand(identity) else { return }
        queue.enqueueOnDemand(identity)
        // The request wins: the last prepared item that has not started gives up its room.
        while reservedByteCount() > byteLimit, queue.hasPreparedIdentities { queue.removeLastPrepared() }
        startDrainingIfNeeded()
    }

    private func startDrainingIfNeeded() {
        guard drainTask == nil, !queue.isEmpty else { return }
        drainTask = Task(priority: .utility) { [weak self] in
            await self?.drain()
        }
    }

    /// Loads queued identities one after another, then ends the task.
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
            // Icons are decoration: the held or generic icon stays, and a later prepare is the retry.
            guard inFlight?.isDiscarded != true else { return }
            if let running = inFlight, running.isNamedByPrepare {
                // Once only: the next load starts with the mark clear, so a second failure is recorded.
                queue.requeue(identity, isOnDemand: running.isOnDemand)
                return
            }
            failedIdentities.insert(identity)
            return
        }
        guard inFlight?.isDiscarded != true else { return }
        switch outcome {
        case .unchanged:
            // The check ran against an icon that has been removed since (and the app was asked for again):
            // nothing would be stored, so load it again, this time with nothing held.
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
            // Only an icon somebody asked for may push others out.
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

    /// Reads the stamp and, only when it changed, decodes; runs on the global executor, never the main actor.
    ///
    /// The global pool has one thread per core and does not grow; this holds one while it works. Production
    /// cannot exceed that: the cache runs one load at a time (and `FolderApplicationCatalog` holds one more
    /// for a scan), so two threads are the most TakeOff ever blocks.
    @concurrent
    private static func load(path: String, heldStamp: IconStamp?, using decoder: IconDecoder) async throws -> LoadOutcome {
        let stamp = try decoder.readStamp(path)
        if stamp == heldStamp { return .unchanged }
        return .decoded(try decoder.decode(path), stamp)
    }
}
