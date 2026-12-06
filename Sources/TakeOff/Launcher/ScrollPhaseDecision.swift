/// A swipe or momentum phase, independent of AppKit.
enum ScrollPhase: Equatable {
    /// No phase, as from a wheel mouse.
    case none
    /// Fingers down, not moving yet.
    case mayBegin
    /// Started.
    case began
    /// Moving, or resting in place.
    case changed
    /// Fingers lifted.
    case ended
    /// The system abandoned it.
    case cancelled
}

/// One scroll event. Positive horizontal points advance.
struct ScrollSample {
    /// The fingers' phase.
    let phase: ScrollPhase
    /// The momentum phase; `none` outside momentum.
    let momentumPhase: ScrollPhase
    /// Movement along the carousel; positive advances.
    let horizontalPoints: Double
    /// Movement across it, used to ignore mostly vertical swipes.
    let verticalPoints: Double

    /// False for mostly vertical movement. Written as a negation so NaN still reaches the presenter, which reports it.
    var isHorizontal: Bool { !(abs(horizontalPoints) <= abs(verticalPoints)) }
}

/// What a scroll event asks for.
enum ScrollCommand: Equatable {
    /// A swipe started.
    case gestureBegan
    /// Move with the fingers.
    case scrolled(points: Double)
    /// Move with momentum.
    case momentumScrolled(points: Double)
    /// Snap now.
    case settle
    /// Snap after a delay, replacing any pending snap.
    case settleLater(seconds: Double)
    /// Cancel the pending snap; the gesture or momentum continues.
    case cancelWaitingSettle
}

/// Turns scroll phases into commands. Tracks phases even with no movement, since gesture-ending events carry none.
struct ScrollPhaseDecision {
    private var isGestureInProgress = false

    /// The commands for the next event, in order.
    mutating func commands(for sample: ScrollSample) -> [ScrollCommand] {
        if sample.momentumPhase != .none { return momentumCommands(for: sample) }

        let movement: [ScrollCommand] = sample.isHorizontal ? [.scrolled(points: sample.horizontalPoints)] : []
        switch sample.phase {
        case .none:
            return movement.isEmpty ? [] : movement + [.settleLater(seconds: Timing.phaselessPauseSeconds)]
        case .mayBegin:
            return []
        case .began:
            isGestureInProgress = true
            return [.cancelWaitingSettle, .gestureBegan] + movement
        case .changed:
            // A Magic Mouse sends no "began", and a swipe may already be under way at summon.
            let start: [ScrollCommand] = isGestureInProgress ? [] : [.gestureBegan]
            isGestureInProgress = true
            return [.cancelWaitingSettle] + start + movement
        case .ended, .cancelled:
            isGestureInProgress = false
            return movement + [.settleLater(seconds: Timing.momentumGraceSeconds)]
        }
    }

    private mutating func momentumCommands(for sample: ScrollSample) -> [ScrollCommand] {
        isGestureInProgress = false
        let movement: [ScrollCommand] = sample.isHorizontal ? [.momentumScrolled(points: sample.horizontalPoints)] : []
        let isOver = sample.momentumPhase == .ended || sample.momentumPhase == .cancelled
        return [.cancelWaitingSettle] + movement + (isOver ? [.settle] : [])
    }
}
