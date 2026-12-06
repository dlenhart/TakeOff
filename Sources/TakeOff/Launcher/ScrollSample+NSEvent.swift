import AppKit
import TakeOffCore

extension ScrollPhase {
    /// AppKit's phase; a resting finger still counts as part of the gesture.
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
    /// One wheel notch moves one item.
    private static let pointsPerLine = CarouselMotion.pointsPerItem

    /// Reads AppKit's values, flipping the sign so content moving left advances. The user's scroll direction is
    /// already applied.
    init(
        phase: NSEvent.Phase, momentumPhase: NSEvent.Phase, scrollingDeltaX: Double, scrollingDeltaY: Double,
        hasPreciseScrollingDeltas: Bool
    ) {
        let pointsPerUnit = hasPreciseScrollingDeltas ? 1 : Self.pointsPerLine
        self.init(
            phase: ScrollPhase(phase), momentumPhase: ScrollPhase(momentumPhase),
            horizontalPoints: -scrollingDeltaX * pointsPerUnit, verticalPoints: scrollingDeltaY * pointsPerUnit)
    }

    /// Reads a scroll event.
    init(_ event: NSEvent) {
        self.init(
            phase: event.phase, momentumPhase: event.momentumPhase,
            scrollingDeltaX: event.scrollingDeltaX, scrollingDeltaY: event.scrollingDeltaY,
            hasPreciseScrollingDeltas: event.hasPreciseScrollingDeltas)
    }
}
