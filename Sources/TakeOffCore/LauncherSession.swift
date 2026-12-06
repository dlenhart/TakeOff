import Foundation

/// State for one summon: the query, the resulting layout, and the carousel position.
public struct LauncherSession: Equatable, Sendable {
    /// The text last passed to `updateQuery`, untrimmed.
    public private(set) var query: String
    /// Apps in slot order for the current query.
    public private(set) var layout: CarouselLayout
    /// Changed only through the methods below, so it always matches `layout`.
    public private(set) var motion: CarouselMotion

    private let applications: [InstalledApplication]
    private let scores: [ApplicationIdentity: Double]
    private let prioritizedIdentities: [ApplicationIdentity]

    /// Starts unfiltered. `prioritizedIdentities` rank ahead of the rest, in that order, for every query.
    public init(
        applications: [InstalledApplication],
        scores: [ApplicationIdentity: Double],
        prioritizedIdentities: [ApplicationIdentity] = []
    ) {
        self.applications = applications
        self.scores = scores
        self.prioritizedIdentities = prioritizedIdentities
        self.query = ""
        let layout = Self.makeLayout(query: "", applications: applications, scores: scores, prioritizedIdentities: prioritizedIdentities)
        self.layout = layout
        self.motion = Self.makeMotion(for: layout)
    }

    /// The app in the centre; nil when nothing matches.
    public var selectedApplication: InstalledApplication? {
        guard let selectedIndex = motion.selectedIndex else { return nil }
        return layout.applications[selectedIndex]
    }

    /// See `CarouselMotion.step(_:)`.
    public mutating func step(_ direction: Int) {
        motion.step(direction)
    }

    /// See `CarouselMotion.gestureBegan()`.
    public mutating func gestureBegan() {
        motion.gestureBegan()
    }

    /// See `CarouselMotion.scrolled(byPoints:)`.
    public mutating func scrolled(byPoints delta: Double) throws {
        try motion.scrolled(byPoints: delta)
    }

    /// See `CarouselMotion.momentumScrolled(byPoints:)`.
    public mutating func momentumScrolled(byPoints delta: Double) throws {
        try motion.momentumScrolled(byPoints: delta)
    }

    /// See `CarouselMotion.settle()`.
    public mutating func settle() {
        motion.settle()
    }

    /// Filters by `text` and restarts at the first item.
    public mutating func updateQuery(_ text: String) {
        query = text
        layout = Self.makeLayout(query: text, applications: applications, scores: scores, prioritizedIdentities: prioritizedIdentities)
        motion = Self.makeMotion(for: layout)
    }

    private static func makeLayout(
        query: String,
        applications: [InstalledApplication],
        scores: [ApplicationIdentity: Double],
        prioritizedIdentities: [ApplicationIdentity]
    ) -> CarouselLayout {
        let matches = NameMatcher.matches(query: query, in: applications, scores: scores, prioritizedIdentities: prioritizedIdentities)
        // A blank query is the unfiltered view, which alternates sides.
        let isFiltered = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return SlotArrangement.arrange(matches, isFiltered: isFiltered)
    }

    // Ignores momentum so a flick from before the summon or before typing can't move the new list.
    private static func makeMotion(for layout: CarouselLayout) -> CarouselMotion {
        var motion = CarouselMotion(itemCount: layout.applications.count, isLooping: layout.isLooping)
        motion.ignoreMomentum()
        return motion
    }
}
