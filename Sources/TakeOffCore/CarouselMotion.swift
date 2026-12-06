import Foundation

/// Raised when a scroll delta cannot be applied to the carousel position.
public enum CarouselMotionError: Error, Equatable, Sendable {
    /// The delta, or the position it would produce, is NaN or infinite.
    case nonFiniteDelta
}

/// The single fractional carousel position that every input drives; the view only draws it.
public struct CarouselMotion: Equatable, Sendable {
    /// Scroll distance, in points, that moves the position by one item.
    public static let pointsPerItem = 90.0

    /// Fractional position in items; unbounded when looping, within the item range otherwise.
    public private(set) var position: Double

    private let itemCount: Int
    private let isLooping: Bool
    private var isIgnoringMomentum = false

    /// Creates motion resting on the first item; `itemCount` must not be negative.
    public init(itemCount: Int, isLooping: Bool) {
        precondition(itemCount >= 0, "CarouselMotion requires a non-negative itemCount")
        self.itemCount = itemCount
        self.isLooping = isLooping
        self.position = 0
    }

    /// The item nearest the position, wrapped into range when looping; nil when there are no items.
    public var selectedIndex: Int? {
        guard itemCount > 0 else { return nil }
        return Self.wrappedIndex(ofRounded: roundedPosition, itemCount: itemCount)
    }

    /// Moves one item in `direction` (-1 or +1) from the nearest item.
    ///
    /// Rounds first so a keypress mid-scroll lands on a whole item. Without looping it wraps at
    /// both ends. Momentum is ignored until the next `gestureBegan`, even when there are no items.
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

    /// Marks the start of a new physical gesture, so its momentum is honored again.
    public mutating func gestureBegan() {
        isIgnoringMomentum = false
    }

    /// Moves by `byPoints`; positive is forward and the caller owns the sign convention.
    /// Throws `nonFiniteDelta`, leaving the position unchanged, if the delta or result is not finite.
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

    /// Like `scrolled`, but dropped after `step` or `ignoreMomentum` until the next `gestureBegan`.
    /// The delta is validated first, so a bad value is reported even when it would be dropped.
    public mutating func momentumScrolled(byPoints delta: Double) throws {
        guard delta.isFinite else { throw CarouselMotionError.nonFiniteDelta }
        guard !isIgnoringMomentum else { return }
        try scrolled(byPoints: delta)
    }

    /// Rounds the position to the nearest item; nothing else changes.
    public mutating func settle() {
        guard itemCount > 0 else { return }
        position = roundedPosition
    }

    /// Drops momentum until the next `gestureBegan`, such as when typing takes over.
    public mutating func ignoreMomentum() {
        isIgnoringMomentum = true
    }

    private var roundedPosition: Double {
        position.rounded(.toNearestOrAwayFromZero)
    }

    /// Wraps in Double so an enormous position cannot trap converting to Int.
    private static func wrappedIndex(ofRounded roundedPosition: Double, itemCount: Int) -> Int {
        let count = Double(itemCount)
        var remainder = roundedPosition.truncatingRemainder(dividingBy: count)
        if remainder < 0 { remainder += count }
        // Adding count to a tiny negative remainder can round up to exactly count.
        if remainder >= count { remainder = 0 }
        return Int(remainder)
    }
}
