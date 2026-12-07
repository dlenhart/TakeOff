import AppKit
import Foundation
import Synchronization
import Testing
import TakeOffCore
@testable import TakeOff

/// A decoder that records how it is called; `isHoldingFirstCall` keeps the first decode busy until released or timed out.
final class DecodeRecorder: Sendable {
    private struct State {
        var decodedPaths: [String] = []
        var stampReadPaths: [String] = []
        var mainThreadFlags: [Bool] = []
        var activeCount = 0
        var maximumActiveCount = 0
        var failingPaths: Set<String> = []
        var failuresRemaining: [String: Int] = [:]
        var vanishedPaths: Set<String> = []
        var stampNumbers: [String: Int] = [:]
    }

    private struct DecodeFailure: Error {}
    private struct BundleVanished: Error {}

    private let state = Mutex(State())
    private let image: CGImage
    private let hold = DispatchSemaphore(value: 0)
    private let holdTimeoutSeconds: Double
    private let isHoldingFirstCall: Bool
    private let heldStampReadNumber: Int?
    private let stampHold = DispatchSemaphore(value: 0)
    /// Receives each path as its stamp read begins.
    let stampReadStarted = Mailbox<String>()
    /// Receives each path as its decode begins.
    let started = Mailbox<String>()

    init(isHoldingFirstCall: Bool = false, holdTimeoutSeconds: Double = 5, pixelLength: Int = 256, heldStampReadNumber: Int? = nil) throws {
        self.heldStampReadNumber = heldStampReadNumber
        self.image = try makeTestImage(pixelLength: pixelLength)
        self.isHoldingFirstCall = isHoldingFirstCall
        self.holdTimeoutSeconds = holdTimeoutSeconds
    }

    var decoder: IconDecoder {
        IconDecoder(readStamp: { try self.readStamp($0) }, decode: { try self.decode($0) })
    }

    var decodedPaths: [String] { state.withLock { $0.decodedPaths } }
    var stampReadPaths: [String] { state.withLock { $0.stampReadPaths } }
    var mainThreadFlags: [Bool] { state.withLock { $0.mainThreadFlags } }
    var maximumActiveCount: Int { state.withLock { $0.maximumActiveCount } }

    func fail(on path: String) { state.withLock { _ = $0.failingPaths.insert(path) } }
    func failNextAttempts(_ count: Int, on path: String) { state.withLock { $0.failuresRemaining[path] = count } }
    func stopFailing(on path: String) { state.withLock { _ = $0.failingPaths.remove(path) } }
    func makeBundleVanish(at path: String) { state.withLock { _ = $0.vanishedPaths.insert(path) } }
    func changeBundle(at path: String) { state.withLock { $0.stampNumbers[path, default: 0] += 1 } }
    func releaseHeldCall() { hold.signal() }
    func releaseHeldStampRead() { stampHold.signal() }

    private func readStamp(_ path: String) throws -> IconStamp {
        let number = try state.withLock { state -> Int in
            state.stampReadPaths.append(path)
            if state.vanishedPaths.contains(path) { throw BundleVanished() }
            return state.stampNumbers[path, default: 0]
        }
        stampReadStarted.send(path)
        if let heldStampReadNumber, state.withLock({ $0.stampReadPaths.count }) == heldStampReadNumber {
            _ = stampHold.wait(timeout: .now() + holdTimeoutSeconds)
        }
        return IconStamp(bundleModificationDate: Date(timeIntervalSince1970: Double(number)), infoPropertyListModificationDate: nil)
    }

    private func decode(_ path: String) throws -> CGImage {
        let callNumber = state.withLock { state -> Int in
            state.decodedPaths.append(path)
            state.mainThreadFlags.append(Thread.isMainThread)
            state.activeCount += 1
            state.maximumActiveCount = max(state.maximumActiveCount, state.activeCount)
            return state.decodedPaths.count
        }
        started.send(path)
        defer { state.withLock { $0.activeCount -= 1 } }

        if isHoldingFirstCall {
            // A second decode starting while the first is held also releases it, so overlap is visible, not a hang.
            if callNumber == 1 { _ = hold.wait(timeout: .now() + holdTimeoutSeconds) } else { hold.signal() }
        }
        let shouldFail = state.withLock { state -> Bool in
            if let remaining = state.failuresRemaining[path], remaining > 0 {
                state.failuresRemaining[path] = remaining - 1
                return true
            }
            return state.failingPaths.contains(path)
        }
        if shouldFail { throw DecodeFailure() }
        return image
    }
}

@MainActor
struct IconCacheTests {
    private static let iconBytes = 256 * 256 * 4

    private func application(_ name: String) -> InstalledApplication {
        InstalledApplication(identity: ApplicationIdentity(bundleIdentifier: "test.\(name)", path: "/Apps/\(name).app"), name: name)
    }

    private func applications(_ names: [String]) -> [InstalledApplication] { names.map(application) }

    private func identity(_ name: String) -> ApplicationIdentity { application(name).identity }

    private func path(_ name: String) -> String { "/Apps/\(name).app" }

    private func makeCache(_ recorder: DecodeRecorder, byteLimit: Int = IconCache.defaultByteLimit) -> IconCache {
        IconCache(decoder: recorder.decoder, byteLimit: byteLimit)
    }

    private func settle(_ cache: IconCache) async throws {
        try #require(await finishes { await cache.waitUntilIdle() }, "the cache never became idle")
    }

    // MARK: Where and how decoding runs

    @Test func decodesRunOffTheMainThread() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        #expect(recorder.mainThreadFlags == [false, false])
    }

    @Test func decodesOneAtATime() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true, holdTimeoutSeconds: 0.3)
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b", "c"]))
        try await settle(cache)
        #expect(recorder.decodedPaths.count == 3)
        #expect(recorder.maximumActiveCount == 1)
    }

    @Test func releaseIconsDropsEveryIconAndTheyLoadAgainOnDemand() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")) && cache.holdsIcon(for: identity("b")))
        cache.releaseIcons()
        #expect(!cache.holdsIcon(for: identity("a")) && !cache.holdsIcon(for: identity("b")))
        _ = cache.icon(for: identity("b"))
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("b")))
        #expect(!cache.holdsIcon(for: identity("a")))
    }

    @Test func prepareAgainIfReleasedPreparesTheLastListAgainOnlyAfterARelease() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        cache.prepareAgainIfReleased()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b"].map(path))
        cache.releaseIcons()
        cache.prepareAgainIfReleased()
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")) && cache.holdsIcon(for: identity("b")))
        #expect(recorder.decodedPaths == ["a", "b", "a", "b"].map(path))
    }

    @Test func prepareDecodesInTheGivenOrder() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        cache.prepare(applications(["e", "b", "d", "a", "c"]))
        try await settle(cache)
        #expect(recorder.decodedPaths == ["e", "b", "d", "a", "c"].map(path))
    }

    @Test func iconForReturnsWhileTheDecodeIsStillHeldOffTheMainThread() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true, holdTimeoutSeconds: 1)
        let cache = makeCache(recorder)
        _ = cache.icon(for: identity("a"))
        // Back already, yet nothing has been decoded: the work is queued, not done on the calling thread.
        #expect(recorder.decodedPaths.isEmpty)
        #expect(await recorder.started.next() == path("a"))
        #expect(recorder.mainThreadFlags == [false])
        recorder.releaseHeldCall()
        try await settle(cache)
    }

    @Test func hasNoTaskWhileIdle() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        #expect(!cache.isBusy)
        cache.prepare([])
        #expect(!cache.isBusy)
        cache.prepare(applications(["a"]))
        #expect(cache.isBusy)
        try await settle(cache)
        #expect(!cache.isBusy)
    }

    // MARK: Requests

    @Test func aMissReturnsTheGenericIconAndQueuesNextWithoutDuplicates() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b", "c"]))
        #expect(await recorder.started.next() == path("a"))

        let generic = cache.icon(for: identity("z"))
        #expect(cache.icon(for: identity("z")) === generic)
        // Already queued or running: asking never queues a second decode; a queued item just moves to the front.
        _ = cache.icon(for: identity("b"))
        _ = cache.icon(for: identity("a"))
        cache.prepare(applications(["a", "b", "c", "z"]))

        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b", "z", "c"].map(path))
    }

    @Test func aMissIsQueuedEvenWhenFullAndEvictsTheLeastRecentlyRequestedIcon() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder, byteLimit: 2 * Self.iconBytes)
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        _ = cache.icon(for: identity("a"))

        _ = cache.icon(for: identity("z"))
        try await settle(cache)

        #expect(cache.holdsIcon(for: identity("z")))
        #expect(cache.holdsIcon(for: identity("a")))
        #expect(!cache.holdsIcon(for: identity("b")))
        // The evicted icon is not decoded again on its own.
        #expect(recorder.decodedPaths == ["a", "b", "z"].map(path))
        #expect(!cache.isBusy)
    }

    @Test func aMissTakesTheRoomOfTheLastPreparedItemThatHasNotStarted() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder, byteLimit: 3 * Self.iconBytes)
        cache.prepare(applications(["a", "b", "c"]))
        #expect(await recorder.started.next() == path("a"))
        _ = cache.icon(for: identity("z"))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "z", "b"].map(path))
    }

    @Test func aPreparedIconNeverEvictsAnything() async throws {
        // Real icons are 300 pixels wide, larger than the 256 pixels the queue budgets for, so the third overflows.
        let recorder = try DecodeRecorder(pixelLength: 300)
        let cache = makeCache(recorder, byteLimit: 3 * Self.iconBytes)
        var readyIdentities: [ApplicationIdentity] = []
        cache.onIconReady = { readyIdentities.append($0) }
        cache.prepare(applications(["a", "b", "c"]))
        try await settle(cache)
        #expect(readyIdentities == [identity("a"), identity("b")])
        #expect(cache.holdsIcon(for: identity("a")) && cache.holdsIcon(for: identity("b")))
        #expect(!cache.holdsIcon(for: identity("c")))
    }

    @Test func iconsLargerThanTheirBudgetedSizeAreCheckedByTheirRealSize() async throws {
        let recorder = try DecodeRecorder(pixelLength: 512)
        let cache = makeCache(recorder, byteLimit: 3 * Self.iconBytes)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        cache.prepare(applications(["a", "b", "c"]))
        try await settle(cache)
        #expect(readyCount == 0)
        #expect(!cache.holdsIcon(for: identity("a")))
    }

    @Test func anIconLargerThanTheWholeLimitIsRefusedAndNotRetriedUntilPrepare() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder, byteLimit: 1_000)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        _ = cache.icon(for: identity("a"))
        try await settle(cache)
        #expect(readyCount == 0)
        #expect(!cache.holdsIcon(for: identity("a")))

        _ = cache.icon(for: identity("a"))
        #expect(!cache.isBusy)
        #expect(recorder.decodedPaths.count == 1)

        cache.prepare(applications(["a"]))
        _ = cache.icon(for: identity("a"))
        try await settle(cache)
        #expect(recorder.decodedPaths.count == 2)
    }

    @Test func holdsOnlyAsManyPreparedIconsAsFitInTwentyFourMegabytes() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        let names = (0..<120).map { "app\($0)" }
        cache.prepare(applications(names))
        try await settle(cache)
        // 256 x 256 pixels x 4 bytes = 256 KiB each, so exactly 96 fit in 24 MiB.
        #expect(recorder.decodedPaths == names.prefix(96).map(path))
    }

    @Test func reportsEachDecodedIconOnceAndHandsOutItAt128Points() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        var readyIdentities: [ApplicationIdentity] = []
        cache.onIconReady = { readyIdentities.append($0) }
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        #expect(readyIdentities == [identity("a"), identity("b")])
        #expect(cache.icon(for: identity("a")).size == NSSize(width: 128, height: 128))
        #expect(!cache.isBusy)
    }

    // MARK: Failures

    @Test func aFailedDecodeKeepsTheGenericIconAndIsRetriedOnlyWhenPrepareNamesItAgain() async throws {
        let recorder = try DecodeRecorder()
        recorder.fail(on: path("a"))
        let cache = makeCache(recorder)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(readyCount == 0)

        _ = cache.icon(for: identity("a"))
        #expect(!cache.isBusy)
        #expect(recorder.decodedPaths.count == 1)

        recorder.stopFailing(on: path("a"))
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(recorder.decodedPaths.count == 2)
        #expect(readyCount == 1)
    }

    @Test func aFailureForAnApplicationNoLongerListedIsForgotten() async throws {
        let recorder = try DecodeRecorder()
        recorder.fail(on: path("a"))
        let cache = makeCache(recorder)
        cache.prepare(applications(["a"]))
        try await settle(cache)

        recorder.stopFailing(on: path("a"))
        cache.prepare(applications(["b"]))
        try await settle(cache)
        _ = cache.icon(for: identity("a"))
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b", "a"].map(path))
    }

    // MARK: Lists changing

    @Test func iconsOfApplicationsNoLongerListedFreeTheirShare() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder, byteLimit: 2 * Self.iconBytes)
        cache.prepare(applications(["a", "b"]))
        try await settle(cache)
        cache.prepare(applications(["c", "d"]))
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b", "c", "d"].map(path))
        #expect(!cache.holdsIcon(for: identity("a")))
    }

    @Test func queuedApplicationsNoLongerListedAreNotDecoded() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b", "c"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["a"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == [path("a")])
    }

    @Test func theResultForARunningDecodeOfAnUnlistedApplicationIsDiscarded() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        var readyIdentities: [ApplicationIdentity] = []
        cache.onIconReady = { readyIdentities.append($0) }
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(readyIdentities == [identity("b")])
        #expect(!cache.holdsIcon(for: identity("a")))
    }

    // MARK: Stale icons

    @Test func anUnchangedBundleIsCheckedButNotDecodedAgain() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        cache.prepare(applications(["a"]))
        try await settle(cache)
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(recorder.stampReadPaths.count == 2)
        #expect(recorder.decodedPaths.count == 1)
        #expect(readyCount == 1)
    }

    @Test func aChangedBundleGetsANewImageAnnouncedOnce() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        cache.prepare(applications(["a"]))
        try await settle(cache)
        let oldImage = cache.icon(for: identity("a"))

        recorder.changeBundle(at: path("a"))
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(recorder.decodedPaths.count == 2)
        #expect(readyCount == 2)
        #expect(cache.icon(for: identity("a")) !== oldImage)
    }

    @Test func aVanishedBundleFailsAndTheOldImageStays() async throws {
        let recorder = try DecodeRecorder()
        let cache = makeCache(recorder)
        var readyCount = 0
        cache.onIconReady = { _ in readyCount += 1 }
        cache.prepare(applications(["a"]))
        try await settle(cache)
        let oldImage = cache.icon(for: identity("a"))

        recorder.makeBundleVanish(at: path("a"))
        recorder.changeBundle(at: path("a"))
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(readyCount == 1)
        #expect(recorder.decodedPaths.count == 1)
        #expect(cache.icon(for: identity("a")) === oldImage)
    }

    // MARK: Requests for an icon whose result was discarded

    private func readyCounts(_ cache: IconCache) -> Counter {
        let counter = Counter()
        cache.onIconReady = { counter.identities.append($0) }
        return counter
    }

    private final class Counter {
        var identities: [ApplicationIdentity] = []
        func count(of identity: ApplicationIdentity) -> Int { identities.filter { $0 == identity }.count }
    }

    @Test func askingForAnIconWhileItsDecodeIsDiscardedKeepsTheResult() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        _ = cache.icon(for: identity("a"))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 1)
        #expect(ready.count(of: identity("b")) == 1)
    }

    @Test func namingAnAppAgainWhileItsDecodeIsDiscardedKeepsTheResult() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        cache.prepare(applications(["a", "b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 1)
        #expect(ready.count(of: identity("b")) == 1)
    }

    @Test func askingAndNamingTogetherWhileItsDecodeIsDiscardedKeepsTheResult() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        _ = cache.icon(for: identity("a"))
        cache.prepare(applications(["a", "b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 1)
    }

    @Test func aRecheckOfARemovedIconIsLoadedAgainWhenTheAppIsAskedForAgain() async throws {
        let recorder = try DecodeRecorder(heldStampReadNumber: 2)
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a"]))
        try await settle(cache)
        #expect(ready.count(of: identity("a")) == 1)

        // The second stamp read is the re-check; hold it while the icon is removed and then asked for again.
        cache.prepare(applications(["a"]))
        #expect(await recorder.stampReadStarted.next() == path("a"))
        #expect(await recorder.stampReadStarted.next() == path("a"))
        cache.prepare(applications(["b"]))
        #expect(!cache.holdsIcon(for: identity("a")))
        _ = cache.icon(for: identity("a"))
        recorder.releaseHeldStampRead()
        try await settle(cache)

        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 2)
        #expect(recorder.decodedPaths.filter { $0 == path("a") }.count == 2)
    }

    @Test func aRecheckOfARemovedIconIsLoadedAgainWhenPrepareNamesTheAppAgain() async throws {
        let recorder = try DecodeRecorder(heldStampReadNumber: 2)
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a"]))
        try await settle(cache)

        cache.prepare(applications(["a"]))
        #expect(await recorder.stampReadStarted.next() == path("a"))
        #expect(await recorder.stampReadStarted.next() == path("a"))
        cache.prepare(applications(["b"]))
        #expect(!cache.holdsIcon(for: identity("a")))
        cache.prepare(applications(["a", "b"]))
        recorder.releaseHeldStampRead()
        try await settle(cache)

        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 2)
    }

    @Test func askingForAnIconMarksItsRunningLoadOnDemandSoLaterPreparesKeepIt() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        _ = cache.icon(for: identity("a"))
        cache.prepare(applications(["b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")))
    }

    @Test func aLoadThatFailsWhilePrepareNamesItsAppAgainIsRetriedOnceAndThenHeld() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        recorder.failNextAttempts(1, on: path("a"))
        let cache = makeCache(recorder)
        let ready = readyCounts(cache)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        cache.prepare(applications(["a", "b"]))
        recorder.releaseHeldCall()
        try await settle(cache)

        #expect(recorder.decodedPaths.filter { $0 == path("a") }.count == 2)
        #expect(cache.holdsIcon(for: identity("a")))
        #expect(ready.count(of: identity("a")) == 1)
    }

    @Test func aDiscardedLoadThatFailsIsNotRecordedSoAskingLaterLoadsIt() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        recorder.failNextAttempts(1, on: path("a"))
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b"].map(path))

        _ = cache.icon(for: identity("a"))
        try await settle(cache)
        #expect(cache.holdsIcon(for: identity("a")))
    }

    @Test func aDiscardedLoadThatFailsIsNotRetriedOnItsOwnEvenIfItWasNamedBefore() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        recorder.failNextAttempts(1, on: path("a"))
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["a", "b"]))
        cache.prepare(applications(["b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "b"].map(path))
    }

    @Test func aLoadThatFailsBothTimesIsRecordedAsFailedAfterExactlyTwoAttempts() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        recorder.failNextAttempts(10, on: path("a"))
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["b"]))
        cache.prepare(applications(["a", "b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths.filter { $0 == path("a") }.count == 2)

        // Recorded as failed: asking does not try again.
        _ = cache.icon(for: identity("a"))
        #expect(!cache.isBusy)
        #expect(recorder.decodedPaths.filter { $0 == path("a") }.count == 2)
    }

    @Test func prepareFollowsTheNewOrderForQueuedItems() async throws {
        let recorder = try DecodeRecorder(isHoldingFirstCall: true)
        let cache = makeCache(recorder)
        cache.prepare(applications(["a", "b", "c", "d"]))
        #expect(await recorder.started.next() == path("a"))
        cache.prepare(applications(["a", "d", "c", "b"]))
        recorder.releaseHeldCall()
        try await settle(cache)
        #expect(recorder.decodedPaths == ["a", "d", "c", "b"].map(path))
    }

    @Test func theSystemStampThrowsForABundleThatIsNotThere() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let missing = tree.path("Nothing.app")
        #expect(throws: (any Error).self) { try IconDecoder.system.readStamp(missing) }
    }

    @Test func theSystemStampChangesWhenTheInfoPropertyListChanges() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("One.app")
        let first = try IconDecoder.system.readStamp(tree.path("One.app"))
        let plist = tree.url.appending(path: "One.app/Contents/Info.plist")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: plist.path(percentEncoded: false))
        let second = try IconDecoder.system.readStamp(tree.path("One.app"))
        #expect(first != second)
        #expect(second.infoPropertyListModificationDate == Date(timeIntervalSince1970: 1_000))
    }

    // MARK: System stamps

    private func setDate(_ seconds: Double, ofItemAt url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: url.path(percentEncoded: false))
    }

    @Test func theSystemStampFollowsLinksToTheBundle() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let real = try tree.makeApplication("Outside/Real.app")
        try tree.makeLink("Root/Alias.app", to: real)
        #expect(try IconDecoder.system.readStamp(tree.path("Root/Alias.app")) == IconDecoder.system.readStamp(tree.path("Outside/Real.app")))

        // Retouching the target must change what the link reports.
        let before = try IconDecoder.system.readStamp(tree.path("Root/Alias.app"))
        try setDate(2_000, ofItemAt: real.appending(path: "Contents/Info.plist"))
        let after = try IconDecoder.system.readStamp(tree.path("Root/Alias.app"))
        #expect(after != before)
        #expect(after.infoPropertyListModificationDate == Date(timeIntervalSince1970: 2_000))
    }

    @Test func theSystemStampOfADanglingLinkThrows() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeLink("Root/Broken.app", to: tree.url.appending(path: "Nowhere.app"))
        #expect(throws: (any Error).self) { try IconDecoder.system.readStamp(tree.path("Root/Broken.app")) }
    }

    @Test func theSystemStampChangesWhenOnlyTheBundleDateChanges() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let bundle = try tree.makeApplication("One.app")
        try setDate(1_000, ofItemAt: bundle.appending(path: "Contents/Info.plist"))
        try setDate(1_000, ofItemAt: bundle)
        let first = try IconDecoder.system.readStamp(tree.path("One.app"))
        try setDate(5_000, ofItemAt: bundle)
        let second = try IconDecoder.system.readStamp(tree.path("One.app"))
        #expect(first.infoPropertyListModificationDate == second.infoPropertyListModificationDate)
        #expect(first != second)
    }

    @Test func theSystemStampChangesWhenOnlyTheInfoPropertyListDateChanges() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let bundle = try tree.makeApplication("One.app")
        try setDate(1_000, ofItemAt: bundle.appending(path: "Contents/Info.plist"))
        try setDate(1_000, ofItemAt: bundle)
        let first = try IconDecoder.system.readStamp(tree.path("One.app"))
        try setDate(5_000, ofItemAt: bundle.appending(path: "Contents/Info.plist"))
        try setDate(1_000, ofItemAt: bundle)
        let second = try IconDecoder.system.readStamp(tree.path("One.app"))
        #expect(first.bundleModificationDate == second.bundleModificationDate)
        #expect(first != second)
    }

    @Test func aMissingInfoPropertyListLeavesItsDateOutButAnyOtherFailureThrows() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeFolder("Bare.app")
        let bare = try IconDecoder.system.readStamp(tree.path("Bare.app"))
        #expect(bare.bundleModificationDate != nil)
        #expect(bare.infoPropertyListModificationDate == nil)

        let contents = try tree.makeFolder("Locked.app/Contents")
        try tree.makeApplication("Locked.app")
        try tree.setPermissions(0o000, of: contents)
        #expect(throws: (any Error).self) { try IconDecoder.system.readStamp(tree.path("Locked.app")) }
    }
}
