/// The phase of a swipe or of its momentum, independent of AppKit.
enum ScrollPhase: Equatable {
    /// The event has no phase, as from a wheel mouse.
    case none
    /// Fingers touch the surface but have not moved yet.
    case mayBegin
    /// The gesture starts.
    case began
    /// The gesture continues, or the fingers rest in place.
    case changed
    /// The fingers lifted.
    case ended
    /// The system abandoned the gesture.
    case cancelled
}

/// One scroll event. Positive horizontal points advance the carousel.
struct ScrollSample {
    /// The phase of the fingers' own movement.
    let phase: ScrollPhase
    /// The phase of the momentum that follows a lift; `none` outside momentum.
    let momentumPhase: ScrollPhase
    /// Movement along the carousel, already turned so that positive advances.
    let horizontalPoints: Double
    /// Movement across the carousel; only used to ignore mostly vertical swipes.
    let verticalPoints: Double

    /// Mostly vertical movement must not move the carousel. Written as a negation so that a value that is not a
    /// number counts as movement and reaches the presenter, which reports it.
    var isHorizontal: Bool { !(abs(horizontalPoints) <= abs(verticalPoints)) }
}

/// What a scroll event asks for.
enum ScrollCommand: Equatable {
    /// Tell the presenter a swipe starts.
    case gestureBegan
    /// Move with the fingers.
    case scrolled(points: Double)
    /// Move with the momentum.
    case momentumScrolled(points: Double)
    /// Snap to the nearest item now.
    case settle
    /// Replaces any settle still waiting.
    case settleLater(seconds: Double)
    /// Drop a waiting settle, because the gesture goes on or momentum follows.
    case cancelWaitingSettle
}

/// Turns the sequence of scroll phases into commands.
///
/// Phases are tracked even when the movement is vertical or zero, since the events that end a gesture carry no movement.
struct ScrollPhaseDecision {
    /// How long momentum may take to follow a gesture.
    static let momentumGraceSeconds = 0.050
    /// How long a device without phases may pause before the carousel snaps.
    static let phaselessPauseSeconds = 0.110

    private var isGestureInProgress = false

    /// The commands for the next event, in the order they must be carried out.
    mutating func commands(for sample: ScrollSample) -> [ScrollCommand] {
        if sample.momentumPhase != .none { return momentumCommands(for: sample) }

        let movement: [ScrollCommand] = sample.isHorizontal ? [.scrolled(points: sample.horizontalPoints)] : []
        switch sample.phase {
        case .none:
            return movement.isEmpty ? [] : movement + [.settleLater(seconds: Self.phaselessPauseSeconds)]
        case .mayBegin:
            return []
        case .began:
            isGestureInProgress = true
            return [.cancelWaitingSettle, .gestureBegan] + movement
        case .changed:
            // A Magic Mouse sends no "began", and a swipe may already be under way when the panel appears.
            let start: [ScrollCommand] = isGestureInProgress ? [] : [.gestureBegan]
            isGestureInProgress = true
            return [.cancelWaitingSettle] + start + movement
        case .ended, .cancelled:
            isGestureInProgress = false
            return movement + [.settleLater(seconds: Self.momentumGraceSeconds)]
        }
    }

    private mutating func momentumCommands(for sample: ScrollSample) -> [ScrollCommand] {
        isGestureInProgress = false
        let movement: [ScrollCommand] = sample.isHorizontal ? [.momentumScrolled(points: sample.horizontalPoints)] : []
        let isOver = sample.momentumPhase == .ended || sample.momentumPhase == .cancelled
        return [.cancelWaitingSettle] + movement + (isOver ? [.settle] : [])
    }
}
