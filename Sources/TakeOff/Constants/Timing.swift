import Foundation

/// Durations, in seconds.
enum Timing {
    /// How long carousel icons take to move.
    static let carouselMoveSeconds = 0.150
    /// How long the hover highlight takes to fade.
    static let hoverFadeSeconds = 0.100
    /// How long folder changes are batched before a rescan.
    static let folderChangeBatchingSeconds: TimeInterval = 2
    /// How long momentum may take to follow a lift before the carousel snaps.
    static let momentumGraceSeconds = 0.050
    /// How long a device without scroll phases may pause before the carousel snaps.
    static let phaselessPauseSeconds = 0.110
}
