import Foundation

/// A drawn item and its distance from the centre.
struct CarouselSlot: Equatable {
    /// Index in the filtered list.
    let index: Int
    /// Items from the centre; negative is left.
    let offset: Double
}

/// Where one icon is drawn, relative to the centre.
struct CarouselPlacement: Equatable {
    /// Points from the centre; negative is left.
    let horizontalOffset: Double
    /// Points per side.
    let size: Double
    /// 0 to 1.
    let opacity: Double
}

/// The plate drawn behind a hovered icon.
struct HoverPlate: Equatable {
    /// Points per side.
    let size: Double
    let cornerRadius: Double
}

/// Which items the carousel draws, and where, how big and how opaque.
enum CarouselGeometry {
    /// Items this far from the centre or more aren't drawn.
    static let hiddenDistance = 4.0
    /// Points per side of the centre icon.
    static let centeredIconSize = 128.0

    private static let horizontalOffsets = [0.0, 132, 236, 324, 396]
    private static let sizes = [centeredIconSize, 88, 72, 56, 40]

    /// Where an item `offset` items from the centre is drawn, relative to the centre.
    static func place(offset: Double) -> CarouselPlacement {
        let distance = min(abs(offset), hiddenDistance)
        let horizontalDistance = interpolate(horizontalOffsets, at: distance)
        return CarouselPlacement(
            horizontalOffset: offset < 0 ? -horizontalDistance : horizontalDistance,
            size: interpolate(sizes, at: distance),
            opacity: min(1, hiddenDistance - distance))
    }

    /// The items to draw, left to right. Only looks near `position`, so cost doesn't grow with item count.
    static func drawnSlots(position: Double, itemCount: Int, isLooping: Bool) -> [CarouselSlot] {
        guard itemCount > 0 else { return [] }
        precondition(!isLooping || Double(itemCount) > 2 * hiddenDistance, "a looping carousel needs at least nine items")
        // Reduce a looping position first so the Int conversion is safe.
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

    /// The slot whose icon contains a point measured from the centre icon's middle.
    static func slot(atHorizontal horizontal: Double, vertical: Double, in slots: [CarouselSlot]) -> CarouselSlot? {
        slots.first { slot in
            let place = place(offset: slot.offset)
            return abs(horizontal - place.horizontalOffset) <= place.size / 2 && abs(vertical) <= place.size / 2
        }
    }

    /// Padding around an icon for its hover plate.
    static let hoverPlatePadding = 8.0
    /// Corner radius as a fraction of the plate's size.
    static let hoverPlateCornerRatio = 0.18

    /// Size and corner radius of the plate behind an icon.
    static func hoverPlate(forIconSize iconSize: Double) -> HoverPlate {
        let size = iconSize + 2 * hoverPlatePadding
        return HoverPlate(size: size, cornerRadius: size * hoverPlateCornerRatio)
    }

    private static func interpolate(_ stops: [Double], at distance: Double) -> Double {
        let index = min(Int(distance), stops.count - 2)
        return stops[index] + (stops[index + 1] - stops[index]) * (distance - Double(index))
    }
}
