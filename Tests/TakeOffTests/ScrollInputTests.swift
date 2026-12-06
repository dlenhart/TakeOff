import AppKit
import Testing
import TakeOffCore
@testable import TakeOff

private func sample(
    _ phase: ScrollPhase = .none, momentum: ScrollPhase = .none, x: Double = 0, y: Double = 0
) -> ScrollSample {
    ScrollSample(phase: phase, momentumPhase: momentum, horizontalPoints: x, verticalPoints: y)
}

struct ScrollPhaseDecisionTests {
    private var decision = ScrollPhaseDecision()

    @Test mutating func beganStartsAGesture() {
        #expect(decision.commands(for: sample(.began, x: 5)) == [.cancelWaitingSettle, .gestureBegan, .scrolled(points: 5)])
        #expect(decision.commands(for: sample(.changed, x: 6)) == [.cancelWaitingSettle, .scrolled(points: 6)])
    }

    @Test mutating func changedWithoutBeganStartsAGestureOnce() {
        #expect(decision.commands(for: sample(.changed, x: 5)) == [.cancelWaitingSettle, .gestureBegan, .scrolled(points: 5)])
        #expect(decision.commands(for: sample(.changed, x: 5)) == [.cancelWaitingSettle, .scrolled(points: 5)])
    }

    @Test(arguments: [ScrollPhase.ended, .cancelled])
    func theEndOfAGestureWaitsForMomentumAndTheNextChangedIsANewGesture(ending: ScrollPhase) {
        var decision = ScrollPhaseDecision()
        _ = decision.commands(for: sample(.changed, x: 5))
        #expect(decision.commands(for: sample(ending)) == [.settleLater(seconds: 0.050)])
        #expect(decision.commands(for: sample(.changed, x: 5)) == [.cancelWaitingSettle, .gestureBegan, .scrolled(points: 5)])
    }

    @Test mutating func movementInTheEndingEventIsNotLost() {
        #expect(decision.commands(for: sample(.ended, x: 5)) == [.scrolled(points: 5), .settleLater(seconds: 0.050)])
    }

    /// The order the user's Magic Mouse sends: changed, ended, then momentum began, changed, ended.
    @Test mutating func momentumOnTheNextEventReplacesTheWaitingSettle() {
        _ = decision.commands(for: sample(.changed, x: 5))
        _ = decision.commands(for: sample(.ended))
        #expect(decision.commands(for: sample(momentum: .began, x: 4)) == [.cancelWaitingSettle, .momentumScrolled(points: 4)])
        #expect(decision.commands(for: sample(momentum: .changed, x: 3)) == [.cancelWaitingSettle, .momentumScrolled(points: 3)])
        #expect(decision.commands(for: sample(momentum: .ended)) == [.cancelWaitingSettle, .settle])
    }

    @Test mutating func cancelledMomentumSettles() {
        #expect(decision.commands(for: sample(momentum: .cancelled)) == [.cancelWaitingSettle, .settle])
    }

    @Test mutating func aGestureDuringMomentumIsANewGesture() {
        _ = decision.commands(for: sample(.changed, x: 5))
        _ = decision.commands(for: sample(momentum: .changed, x: 4))
        #expect(decision.commands(for: sample(.changed, x: 5)) == [.cancelWaitingSettle, .gestureBegan, .scrolled(points: 5)])
    }

    @Test mutating func momentumAloneNeverStartsAGesture() {
        #expect(decision.commands(for: sample(momentum: .changed, x: 4)) == [.cancelWaitingSettle, .momentumScrolled(points: 4)])
    }

    @Test mutating func eachPhaselessEventMovesAndRestartsThePause() {
        let commands: [ScrollCommand] = [.scrolled(points: 5), .settleLater(seconds: 0.110)]
        #expect(decision.commands(for: sample(x: 5)) == commands)
        #expect(decision.commands(for: sample(x: 5)) == commands)
    }

    @Test mutating func verticalAndDiagonalMovementIsIgnoredButItsPhasesAreNot() {
        #expect(decision.commands(for: sample(x: 5, y: -6)) == [])
        #expect(decision.commands(for: sample(x: -5, y: 5)) == [])
        #expect(decision.commands(for: sample(.began, x: 5, y: 6)) == [.cancelWaitingSettle, .gestureBegan])
        #expect(decision.commands(for: sample(.changed, x: -7, y: 6)) == [.cancelWaitingSettle, .scrolled(points: -7)])
        #expect(decision.commands(for: sample(.ended)) == [.settleLater(seconds: 0.050)])
        #expect(decision.commands(for: sample(momentum: .changed, x: 1, y: 9)) == [.cancelWaitingSettle])
    }

    @Test mutating func restingFingersDoNothing() {
        #expect(decision.commands(for: sample(.mayBegin)) == [])
    }

    @Test mutating func movementThatIsNotANumberIsPassedOnToBeReported() {
        guard case .scrolled(let points)? = decision.commands(for: sample(.began, x: .nan)).last else {
            Issue.record("the movement was dropped")
            return
        }
        #expect(points.isNaN)
    }
}

@MainActor
struct ScrollInputTests {
    /// A clock for the settle timer that fires only when told to.
    @MainActor
    private final class ManualClock {
        private(set) var startedSeconds: [Double] = []
        private var waiting: [Int: @MainActor () -> Void] = [:]

        var waitingCount: Int { waiting.count }

        func makeTimer() -> SettleTimer {
            SettleTimer { seconds, action in
                let id = self.startedSeconds.count
                self.startedSeconds.append(seconds)
                self.waiting[id] = action
                return { self.waiting[id] = nil }
            }
        }

        func fire() {
            let actions = waiting
            waiting = [:]
            for action in actions.values { action() }
        }
    }

    @MainActor
    private struct Parts {
        let fixture: PresenterFixture
        let input: ScrollInput
        let clock = ManualClock()
        var position: Double? { fixture.shownSession?.motion.position }

        init() async throws {
            fixture = try await PresenterFixture.ready(with: makeLauncherApplications(12))
            input = ScrollInput(presenter: fixture.presenter, settleTimer: clock.makeTimer())
            fixture.presenter.toggle()
        }
    }

    @Test func snapsWhenNoMomentumFollowsWithinFiftyMilliseconds() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(.changed, x: 99))
        parts.input.handle(sample(.ended))
        #expect(parts.position == 1.1)
        #expect(parts.clock.startedSeconds == [0.050])
        parts.clock.fire()
        #expect(parts.position == 1)
        #expect(parts.fixture.updates.last?.isAnimated == true)
    }

    @Test func momentumCancelsTheWaitingSnapAndSnapsAtItsEnd() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(.changed, x: 99))
        parts.input.handle(sample(.ended))
        parts.input.handle(sample(momentum: .began, x: 45))
        #expect(parts.clock.waitingCount == 0)
        #expect(try abs(#require(parts.position) - 1.6) < 1e-9)
        parts.input.handle(sample(momentum: .ended))
        #expect(parts.position == 2)
    }

    @Test func phaselessEventsKeepOneSnapWaiting() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(x: 50))
        parts.input.handle(sample(x: 50))
        #expect(parts.clock.startedSeconds == [0.110, 0.110])
        #expect(parts.clock.waitingCount == 1)
        parts.clock.fire()
        #expect(parts.position == 1)
    }

    @Test func aSwipeUnderWayAtTheSummonMovesAndItsMomentumCounts() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(.changed, x: 90))
        parts.input.handle(sample(.ended))
        parts.input.handle(sample(momentum: .began, x: 90))
        #expect(parts.position == 2)
    }

    @Test func momentumFromBeforeTheSummonDoesNotMove() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(momentum: .changed, x: 90))
        #expect(parts.position == 0)
    }

    @Test func resetDropsTheWaitingSnapAndTheGesture() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(.changed, x: 90))
        parts.input.handle(sample(x: 9))
        #expect(parts.clock.waitingCount == 1)
        parts.fixture.presenter.dismiss()
        parts.input.reset()
        #expect(parts.clock.waitingCount == 0)

        // Without the reset, this would be the old gesture going on and its momentum would be ignored.
        parts.fixture.presenter.toggle()
        parts.input.handle(sample(.changed, x: 90))
        parts.input.handle(sample(.ended))
        parts.input.handle(sample(momentum: .began, x: 90))
        #expect(parts.position == 2)
    }

    @Test func eventsAfterClosingStartNoTimer() async throws {
        let parts = try await Parts()
        parts.input.handle(sample(.changed, x: 90))
        parts.fixture.presenter.dismiss()
        parts.input.reset()
        parts.input.handle(sample(.changed, x: 90))
        parts.input.handle(sample(.ended))
        parts.input.handle(sample(x: 90))
        #expect(parts.clock.startedSeconds.isEmpty)
    }

    @Test func theRealTimerFiresOnceAndCancelledOnesDoNot() async {
        let timer = SettleTimer()
        let fired = Mailbox<String>()
        timer.schedule(afterSeconds: 0.01) { fired.send("replaced") }
        timer.schedule(afterSeconds: 0.02) { fired.send("kept") }
        #expect(await fired.next() == "kept")
        timer.schedule(afterSeconds: 0.01) { fired.send("cancelled") }
        timer.cancel()
        #expect(await fired.next(timeout: .milliseconds(60)) == nil)
    }
}

struct ScrollSampleTests {
    private func makeSample(x: Double, y: Double = 0, isPrecise: Bool = true) -> ScrollSample {
        ScrollSample(phase: .changed, momentumPhase: [], scrollingDeltaX: x, scrollingDeltaY: y, hasPreciseScrollingDeltas: isPrecise)
    }

    @Test func movingTheContentLeftAdvances() {
        #expect(makeSample(x: -30).horizontalPoints == 30)
        #expect(makeSample(x: 30).horizontalPoints == -30)
    }

    @Test func oneWheelLineIsOneItem() {
        #expect(makeSample(x: -2, isPrecise: false).horizontalPoints == 2 * CarouselMotion.pointsPerItem)
        #expect(makeSample(x: -1, isPrecise: false).horizontalPoints == CarouselMotion.pointsPerItem)
        #expect(makeSample(x: 0, y: 2, isPrecise: false).verticalPoints == 2 * CarouselMotion.pointsPerItem)
        #expect(makeSample(x: 0, y: 2).verticalPoints == 2)
    }

    @Test(arguments: [
        (NSEvent.Phase(), ScrollPhase.none), (.mayBegin, .mayBegin), (.began, .began), (.changed, .changed),
        (.stationary, .changed), (.ended, .ended), (.cancelled, .cancelled),
    ])
    func phasesAreTranslated(phase: NSEvent.Phase, expected: ScrollPhase) {
        let sample = ScrollSample(phase: phase, momentumPhase: [], scrollingDeltaX: 0, scrollingDeltaY: 0, hasPreciseScrollingDeltas: true)
        #expect(sample.phase == expected)
        #expect(sample.momentumPhase == .none)
        let momentum = ScrollSample(phase: [], momentumPhase: phase, scrollingDeltaX: 0, scrollingDeltaY: 0, hasPreciseScrollingDeltas: true)
        #expect(momentum.phase == .none)
        #expect(momentum.momentumPhase == expected)
    }
}
