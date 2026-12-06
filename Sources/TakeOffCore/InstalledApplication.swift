import Foundation

/// One installed copy of an app: bundle ID plus path.
public struct ApplicationIdentity: Hashable, Codable, Sendable {
    /// Shared by every copy of the same app.
    public let bundleIdentifier: String
    /// Tells copies with the same bundle ID apart.
    public let path: String

    /// Creates an identity.
    public init(bundleIdentifier: String, path: String) {
        self.bundleIdentifier = bundleIdentifier
        self.path = path
    }
}

/// An app found on disk, with its display name.
public struct InstalledApplication: Hashable, Sendable {
    /// The key for this app's history and score.
    public let identity: ApplicationIdentity
    /// Shown to the user and matched against the query.
    public let name: String

    /// Creates an installed app.
    public init(identity: ApplicationIdentity, name: String) {
        self.identity = identity
        self.name = name
    }
}
