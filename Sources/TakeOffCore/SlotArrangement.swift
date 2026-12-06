import Foundation

/// The applications in carousel slot order, plus whether the carousel wraps.
public struct CarouselLayout: Equatable, Sendable {
    /// Applications in slot order; index 0 is the centered item.
    public let applications: [InstalledApplication]
    /// Whether the carousel wraps around instead of stopping at its ends.
    public let isLooping: Bool

    /// Creates a layout from slot-ordered applications and the looping flag.
    public init(applications: [InstalledApplication], isLooping: Bool) {
        self.applications = applications
        self.isLooping = isLooping
    }
}

/// Places ranked applications into carousel slots.
public enum SlotArrangement {
    private static let loopingThreshold = 9

    /// Index 0 is always the centered item.
    ///
    /// Unfiltered with nine or more, ranks alternate around the center: 1, 2, 4, 6, ...,
    /// then the odd ranks descending to 3, so the best matches sit nearest the center on both sides.
    /// Filtered lists keep rank order. Nine or more loops either way.
    public static func arrange(_ ranked: [InstalledApplication], isFiltered: Bool) -> CarouselLayout {
        let isLooping = ranked.count >= loopingThreshold
        guard isLooping, !isFiltered else {
            return CarouselLayout(applications: ranked, isLooping: isLooping)
        }

        let count = ranked.count
        let largestOddRank = count % 2 == 1 ? count : count - 1
        let ranks = [1]
            + Array(stride(from: 2, through: count, by: 2))
            + Array(stride(from: largestOddRank, through: 3, by: -2))
        return CarouselLayout(applications: ranks.map { ranked[$0 - 1] }, isLooping: true)
    }
}
