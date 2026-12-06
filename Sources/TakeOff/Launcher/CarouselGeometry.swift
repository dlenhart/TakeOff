import Foundation

/// One item that is drawn, and its signed distance in items from the center.
struct CarouselSlot: Equatable {
    /// Position of the item in the filtered list.
    let index: Int
    /// Signed distance in items from the center; negative is left of it.
    let offset: Double
}

/// The measurements of the carousel: which items are drawn, and where, how large and how opaque.
enum CarouselGeometry {
    /// Items at this distance from the center, or further, are not drawn.
    static let hiddenDistance = 4.0
    /// Edge length in points of the centered icon.
    static let centeredIconSize = 128.0

    private static let horizontalOffsets = [0.0, 132, 236, 324, 396]
    private static let sizes = [centeredIconSize, 88, 72, 56, 40]

    /// Where an item `offset` items from the center is drawn, relative to the center.
    static func place(offset: Double) -> (horizontalOffset: Double, size: Double, opacity: Double) {
        let distance = min(abs(offset), hiddenDistance)
        let horizontalDistance = interpolate(horizontalOffsets, at: distance)
        return (
            horizontalOffset: offset < 0 ? -horizontalDistance : horizontalDistance,
            size: interpolate(sizes, at: distance),
            opacity: min(1, hiddenDistance - distance)
        )
    }

    /// The items to draw from left to right; each item appears at most once.
    ///
    /// Only the neighborhood of `position` is visited, so the cost does not grow with the number of items.
    static func drawnSlots(position: Double, itemCount: Int, isLooping: Bool) -> [CarouselSlot] {
        guard itemCount > 0 else { return [] }
        precondition(!isLooping || Double(itemCount) > 2 * hiddenDistance, "a looping carousel needs at least nine items")
        // A looping position is unbounded; reducing it first keeps the conversion to Int safe.
        let center = isLooping ? position.truncatingRemainder(dividingBy: Double(itemCount)) : position
        let firstSlot = Int((center - hiddenDistance).rounded(.down)) + 1
        let lastSlot = Int((center + hiddenDistance).rounded(.up)) - 1
        return (firstSlot...lastSlot).compactMap { slot in
            guard isLooping || (0..<itemCount).contains(slot) else { return nil }
            let remainder = slot % itemCount
            let index = remainder < 0 ? remainder + itemCount : remainder
            return CarouselSlot(index: index, offset: Double(slot) - center)
        }
    }

    /// The drawn slot whose icon contains a point, given relative to the center of the centered icon.
    static func slot(atHorizontal horizontal: Double, vertical: Double, in slots: [CarouselSlot]) -> CarouselSlot? {
        slots.first { slot in
            let place = place(offset: slot.offset)
            return abs(horizontal - place.horizontalOffset) <= place.size / 2 && abs(vertical) <= place.size / 2
        }
    }

    /// The padding around an icon on each side, for the plate that highlights it.
    static let hoverPlatePadding = 8.0
    /// How round the plate's corners are, relative to its edge; the grid mockup uses 18 on about 100.
    static let hoverPlateCornerRatio = 0.18

    /// The edge length and corner radius of the plate behind an icon drawn `iconSize` points wide.
    static func hoverPlate(forIconSize iconSize: Double) -> (size: Double, cornerRadius: Double) {
        let size = iconSize + 2 * hoverPlatePadding
        return (size: size, cornerRadius: size * hoverPlateCornerRatio)
    }

    private static func interpolate(_ stops: [Double], at distance: Double) -> Double {
        let index = min(Int(distance), stops.count - 2)
        return stops[index] + (stops[index + 1] - stops[index]) * (distance - Double(index))
    }
}
