import AppKit
import TakeOffCore

extension ScrollPhase {
    /// Translates AppKit's phase; a finger resting in place is still part of the gesture.
    init(_ phase: NSEvent.Phase) {
        if phase.contains(.cancelled) {
            self = .cancelled
        } else if phase.contains(.ended) {
            self = .ended
        } else if phase.contains(.began) {
            self = .began
        } else if phase.contains(.changed) || phase.contains(.stationary) {
            self = .changed
        } else if phase.contains(.mayBegin) {
            self = .mayBegin
        } else {
            self = .none
        }
    }
}

extension ScrollSample {
    /// One wheel line is one item, because a user with a wheel mouse expects each notch to step once; measuring the
    /// line in the carousel's own unit keeps that true if the unit changes.
    private static let pointsPerLine = CarouselMotion.pointsPerItem

    /// Reads AppKit's values. A movement of the content to the left is negative there and advances the carousel,
    /// so the sign is turned around; the user's scroll direction setting is already applied.
    init(
        phase: NSEvent.Phase, momentumPhase: NSEvent.Phase, scrollingDeltaX: Double, scrollingDeltaY: Double,
        hasPreciseScrollingDeltas: Bool
    ) {
        let pointsPerUnit = hasPreciseScrollingDeltas ? 1 : Self.pointsPerLine
        self.init(
            phase: ScrollPhase(phase), momentumPhase: ScrollPhase(momentumPhase),
            horizontalPoints: -scrollingDeltaX * pointsPerUnit, verticalPoints: scrollingDeltaY * pointsPerUnit)
    }

    /// Reads a scroll wheel event.
    init(_ event: NSEvent) {
        self.init(
            phase: event.phase, momentumPhase: event.momentumPhase,
            scrollingDeltaX: event.scrollingDeltaX, scrollingDeltaY: event.scrollingDeltaY,
            hasPreciseScrollingDeltas: event.hasPreciseScrollingDeltas)
    }
}
