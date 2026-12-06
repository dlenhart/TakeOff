import Foundation

/// The format of `launch-history.json` (ADR 0002):
///
///     {"version": 1, "applications": [{"bundleIdentifier": "com.apple.Safari",
///       "path": "/Applications/Safari.app", "launches": {"2026-11-30": 3}}]}
///
/// `launches` maps a UTC day to a positive count. Changing the shape needs a new version and a migration.
struct LaunchHistoryDocument: Codable, Equatable {
    /// The only version this build reads and writes.
    static let currentVersion = 1

    /// The file's format version.
    let version: Int
    /// One entry per app.
    let applications: [ApplicationRecord]

    /// One app's launches.
    struct ApplicationRecord: Codable, Equatable {
        /// The bundle ID.
        let bundleIdentifier: String
        /// The path, as listed in its folder.
        let path: String
        /// Counts keyed by `yyyy-MM-dd`.
        let launches: [String: Int]
    }
}

/// Reads only `version`, so a newer file is spotted before anything else is decoded.
struct LaunchHistoryVersionProbe: Decodable {
    /// The file's format version.
    let version: Int
}
