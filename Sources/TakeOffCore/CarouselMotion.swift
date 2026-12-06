import Foundation

/// Thrown when a scroll delta can't be applied.
public enum CarouselMotionError: Error, Equatable, Sendable {
    /// The delta, or the resulting position, is NaN or infinite.
    case nonFiniteDelta
}

/// The carousel's fractional position. Every input moves it; the view just draws it.
public struct CarouselMotion: Equatable, Sendable {
    /// Points of scrolling per item.
    public static let pointsPerItem = 90.0

    /// Position in items. Unbounded when looping, clamped to the items otherwise.
    public private(set) var position: Double

    private let itemCount: Int
    private let isLooping: Bool
    private var isIgnoringMomentum = false

    /// Starts on the first item.
    public init(itemCount: Int, isLooping: Bool) {
        precondition(itemCount >= 0, "CarouselMotion requires a non-negative itemCount")
        self.itemCount = itemCount
        self.isLooping = isLooping
        self.position = 0
    }

    /// The item nearest the position, or nil when there are none.
    public var selectedIndex: Int? {
        guard itemCount > 0 else { return nil }
        return Self.wrappedIndex(ofRounded: roundedPosition, itemCount: itemCount)
    }

    /// Moves one item (-1 or +1) from the nearest item, wrapping at the ends.
    /// Rounds first so a key press mid-scroll lands on a whole item, and ignores momentum until the next gesture.
    public mutating func step(_ direction: Int) {
        precondition(direction == -1 || direction == 1, "step direction must be -1 or +1")
        isIgnoringMomentum = true
        guard itemCount > 0 else { return }

        let steppedPosition = roundedPosition + Double(direction)
        if isLooping {
            position = steppedPosition
            return
        }
        position = Double(Self.wrappedIndex(ofRounded: steppedPosition, itemCount: itemCount))
    }

    /// A new gesture started, so its momentum counts again.
    public mutating func gestureBegan() {
        isIgnoringMomentum = false
    }

    /// Moves by `delta` points; positive is forward. Throws `nonFiniteDelta` and stays put on a bad value.
    public mutating func scrolled(byPoints delta: Double) throws {
        guard delta.isFinite else { throw CarouselMotionError.nonFiniteDelta }
        guard itemCount > 0 else { return }

        var newPosition = position + delta / Self.pointsPerItem
        guard newPosition.isFinite else { throw CarouselMotionError.nonFiniteDelta }
        if !isLooping {
            newPosition = min(max(newPosition, 0), Double(itemCount - 1))
        }
        position = newPosition
    }

    /// Like `scrolled`, but ignored after `step` or `ignoreMomentum` until the next gesture.
    /// Validates first so a bad value is reported even when it would be ignored.
    public mutating func momentumScrolled(byPoints delta: Double) throws {
        guard delta.isFinite else { throw CarouselMotionError.nonFiniteDelta }
        guard !isIgnoringMomentum else { return }
        try scrolled(byPoints: delta)
    }

    /// Snaps to the nearest item.
    public mutating func settle() {
        guard itemCount > 0 else { return }
        position = roundedPosition
    }

    /// Ignores momentum until the next gesture, e.g. when typing takes over.
    public mutating func ignoreMomentum() {
        isIgnoringMomentum = true
    }

    private var roundedPosition: Double {
        position.rounded(.toNearestOrAwayFromZero)
    }

    // Wraps in Double so a huge position can't trap when converted to Int.
    private static func wrappedIndex(ofRounded roundedPosition: Double, itemCount: Int) -> Int {
        let count = Double(itemCount)
        var remainder = roundedPosition.truncatingRemainder(dividingBy: count)
        if remainder < 0 { remainder += count }
        // A tiny negative remainder plus count can round up to exactly count.
        if remainder >= count { remainder = 0 }
        return Int(remainder)
    }
}
