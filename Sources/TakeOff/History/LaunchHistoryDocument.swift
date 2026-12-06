import Foundation

/// The on-disk shape of `launch-history.json` (ADR 0002, schema version 1):
///
///     {"version": 1, "applications": [{"bundleIdentifier": "com.apple.Safari",
///       "path": "/Applications/Safari.app", "launches": {"2026-11-30": 3}}]}
///
/// `launches` maps a UTC `yyyy-MM-dd` day to a positive launch count. Changing this shape requires a
/// version increase and a migration.
struct LaunchHistoryDocument: Codable, Equatable {
    /// The only schema version this build reads and writes.
    static let currentVersion = 1

    /// Schema version of the file.
    let version: Int
    /// One entry per application identity.
    let applications: [ApplicationRecord]

    /// The stored launches of one application identity.
    struct ApplicationRecord: Codable, Equatable {
        /// Bundle identifier half of the identity.
        let bundleIdentifier: String
        /// Path half of the identity, as listed in its folder.
        let path: String
        /// Launch counts keyed by `yyyy-MM-dd` text.
        let launches: [String: Int]
    }
}

/// Reads only `version`, so a file from a newer version is recognised before any other field is decoded.
struct LaunchHistoryVersionProbe: Decodable {
    /// Schema version of the file.
    let version: Int
}
