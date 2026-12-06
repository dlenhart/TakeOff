import Testing
@testable import TakeOffCore

private func afterStepThenMomentum(points: Double) -> CarouselMotion {
    var motion = makeMotion(items: 5, isLooping: false)
    motion.step(1)
    try! motion.momentumScrolled(byPoints: points)
    return motion
}

private func afterStepThenGestureThenMomentum(points: Double) -> CarouselMotion {
    var motion = makeMotion(items: 5, isLooping: false)
    motion.step(1)
    motion.gestureBegan()
    try! motion.momentumScrolled(byPoints: points)
    return motion
}

@Suite struct CarouselMotionTests {
    @Test func scrollingMovesFractionallyAndWrapsSelection() {
        #expect(scrolling(points: 135, items: 20, isLooping: true).position == 1.5)
        #expect(scrolling(points: -90, items: 20, isLooping: true).selectedIndex == 19)
    }

    @Test func nonLoopingScrollClamps() {
        #expect(scrolling(points: 9_000, items: 3, isLooping: false).position == 2)
        #expect(scrolling(points: -9_000, items: 3, isLooping: false).position == 0)
    }

    @Test func nonLoopingStepWrapsAtBothEnds() {
        #expect(stepping(-1, items: 3, isLooping: false).selectedIndex == 2)
        var motion = makeMotion(items: 3, isLooping: false)
        motion.step(-1)
        motion.step(1)
        #expect(motion.position == 0)
    }

    @Test func loopingStepLeavesPositionUnbounded() {
        #expect(stepping(-1, items: 3, isLooping: true).position == -1)
        #expect(stepping(-1, items: 3, isLooping: true).selectedIndex == 2)
    }

    @Test func stepRoundsToNearestItemBeforeMoving() {
        #expect({ var m = scrolling(points: 126, items: 5, isLooping: false); m.step(1); return m.position }() == 2)
        #expect({ var m = scrolling(points: 144, items: 5, isLooping: false); m.step(1); return m.position }() == 3)
    }

    @Test func stepIgnoresMomentumUntilGestureBegins() {
        #expect(afterStepThenMomentum(points: 900).position == 1)
        #expect(afterStepThenGestureThenMomentum(points: 90).position == 2)
    }

    @Test func stepOnEmptyCarouselStillIgnoresMomentum() {
        let untouched = makeMotion(items: 0, isLooping: false)
        var stepped = untouched
        stepped.step(1)
        var ignoring = untouched
        ignoring.ignoreMomentum()
        #expect(stepped == ignoring)
        #expect(stepped != untouched)
    }

    @Test func positiveLoopSeamSelectsFirstItemAndSettleKeepsIt() {
        var motion = scrolling(points: 19.5 * 90, items: 20, isLooping: true)
        #expect(motion.selectedIndex == 0)
        motion.settle()
        #expect(motion.selectedIndex == 0)
    }

    @Test func stepFromExactHalfRoundsAwayFromZeroThenMoves() {
        var motion = scrolling(points: 135, items: 5, isLooping: true)
        motion.step(1)
        #expect(motion.position == 3)
    }

    @Test func nonFiniteDeltaThrows() {
        var motion = makeMotion(items: 3, isLooping: true)
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try motion.scrolled(byPoints: .nan) }
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try motion.scrolled(byPoints: .infinity) }
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try motion.momentumScrolled(byPoints: -.infinity) }
    }

    @Test func nonFiniteDeltaThrowsEvenWhenEmptyOrIgnoringMomentum() {
        var empty = makeMotion(items: 0, isLooping: false)
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try empty.scrolled(byPoints: .nan) }
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try empty.momentumScrolled(byPoints: .nan) }
        var ignoring = makeMotion(items: 3, isLooping: false)
        ignoring.ignoreMomentum()
        #expect(throws: CarouselMotionError.nonFiniteDelta) { try ignoring.momentumScrolled(byPoints: .nan) }
    }

    @Test func overflowingPositionThrowsAndLeavesPositionUnchanged() throws {
        var motion = makeMotion(items: 3, isLooping: true)
        var previousPosition = motion.position
        var didThrow = false
        for _ in 0..<200 {
            do {
                try motion.scrolled(byPoints: .greatestFiniteMagnitude)
                previousPosition = motion.position
            } catch {
                #expect(error as? CarouselMotionError == .nonFiniteDelta)
                didThrow = true
                break
            }
        }
        #expect(didThrow)
        #expect(motion.position == previousPosition)
        #expect(motion.position.isFinite)
    }

    @Test func enormousLoopingPositionYieldsInRangeIndex() throws {
        let motion = scrolling(points: 1e300, items: 7, isLooping: true)
        let index = try #require(motion.selectedIndex)
        #expect((0..<7).contains(index))
        let negative = scrolling(points: -1e300, items: 7, isLooping: true)
        #expect((0..<7).contains(try #require(negative.selectedIndex)))
    }

    @Test func emptyCarouselHasNoSelectionAndIgnoresScrolling() throws {
        #expect(CarouselMotion(itemCount: 0, isLooping: false).selectedIndex == nil)
        #expect(scrolling(points: 500, items: 0, isLooping: false).position == 0)
    }

    @Test func halvesRoundAwayFromZero() {
        #expect(scrolling(points: 45, items: 5, isLooping: true).selectedIndex == 1)
        // -0.5 rounds to -1, which wraps to index 2 of 3.
        #expect(scrolling(points: -45, items: 3, isLooping: true).selectedIndex == 2)
    }

    @Test func settleRoundsPositionAndKeepsMomentumIgnored() {
        var motion = scrolling(points: 135, items: 5, isLooping: false)
        motion.ignoreMomentum()
        motion.settle()
        #expect(motion.position == 2)
        try! motion.momentumScrolled(byPoints: 900)
        #expect(motion.position == 2)
    }

    @Test func ignoreMomentumChangesOnlyTheFlag() {
        var motion = scrolling(points: 135, items: 5, isLooping: false)
        motion.ignoreMomentum()
        #expect(motion.position == 1.5)
        try! motion.scrolled(byPoints: 90)
        #expect(motion.position == 2.5)
    }

    @Test func gestureBeganChangesOnlyTheFlag() {
        var motion = scrolling(points: 135, items: 5, isLooping: false)
        motion.gestureBegan()
        #expect(motion.position == 1.5)
    }

    @Test func momentumScrollsWhenNotIgnored() {
        var motion = makeMotion(items: 5, isLooping: false)
        try! motion.momentumScrolled(byPoints: 90)
        #expect(motion.position == 1)
    }
}
