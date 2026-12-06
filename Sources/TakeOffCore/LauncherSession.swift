import Foundation

/// The state of one summon: the query, the layout it produces, and the carousel motion.
public struct LauncherSession: Equatable, Sendable {
    /// The raw text last given to `updateQuery`, untrimmed.
    public private(set) var query: String
    /// The applications in slot order for the current query.
    public private(set) var layout: CarouselLayout
    /// The carousel position, driven through the forwarding methods so it always matches `layout`.
    public private(set) var motion: CarouselMotion

    private let applications: [InstalledApplication]
    private let scores: [ApplicationIdentity: Double]
    private let prioritizedIdentities: [ApplicationIdentity]

    /// Starts with an empty query: every application, ranked by `scores`, arranged unfiltered.
    /// `prioritizedIdentities` apps rank ahead of the rest within each match quality, in the given order, for every later query too.
    /// Momentum is ignored until the first `gestureBegan`.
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

    /// The application under the carousel center; nil when nothing matches.
    public var selectedApplication: InstalledApplication? {
        guard let selectedIndex = motion.selectedIndex else { return nil }
        return layout.applications[selectedIndex]
    }

    /// Forwards to `CarouselMotion.step(_:)`.
    public mutating func step(_ direction: Int) {
        motion.step(direction)
    }

    /// Forwards to `CarouselMotion.gestureBegan()`.
    public mutating func gestureBegan() {
        motion.gestureBegan()
    }

    /// Forwards to `CarouselMotion.scrolled(byPoints:)`, including its `nonFiniteDelta` error.
    public mutating func scrolled(byPoints delta: Double) throws {
        try motion.scrolled(byPoints: delta)
    }

    /// Forwards to `CarouselMotion.momentumScrolled(byPoints:)`, including its `nonFiniteDelta` error.
    public mutating func momentumScrolled(byPoints delta: Double) throws {
        try motion.momentumScrolled(byPoints: delta)
    }

    /// Forwards to `CarouselMotion.settle()`.
    public mutating func settle() {
        motion.settle()
    }

    /// Stores `text`, rebuilds the layout from the original applications and scores, and restarts motion.
    ///
    /// Motion returns to 0 with momentum ignored, so scroll inertia from before typing cannot move the new list.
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
        // A blank query is the unfiltered view, which gets the alternating arrangement.
        let isFiltered = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return SlotArrangement.arrange(matches, isFiltered: isFiltered)
    }

    /// Fresh motion at 0 with momentum ignored, so inertia from a flick that began before the summon
    /// or before typing cannot move the list until a new gesture begins.
    private static func makeMotion(for layout: CarouselLayout) -> CarouselMotion {
        var motion = CarouselMotion(itemCount: layout.applications.count, isLooping: layout.isLooping)
        motion.ignoreMomentum()
        return motion
    }
}
