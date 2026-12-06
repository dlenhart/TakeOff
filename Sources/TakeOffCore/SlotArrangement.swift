import Foundation

/// Apps in carousel order, and whether the carousel wraps.
public struct CarouselLayout: Equatable, Sendable {
    /// Index 0 is the centre.
    public let applications: [InstalledApplication]
    /// Wraps around instead of stopping at the ends.
    public let isLooping: Bool

    /// Creates a layout.
    public init(applications: [InstalledApplication], isLooping: Bool) {
        self.applications = applications
        self.isLooping = isLooping
    }
}

/// Places ranked apps into carousel slots.
public enum SlotArrangement {
    private static let loopingThreshold = 9

    /// Index 0 is the centre. An unfiltered list long enough to loop alternates sides (1, 2, 4, 6, ..., 5, 3) so the
    /// best apps sit next to the centre on both sides; a filtered list keeps rank order.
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
