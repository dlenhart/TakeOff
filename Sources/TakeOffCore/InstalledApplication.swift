import Foundation

/// Identifies an installed application by bundle identifier and location.
public struct ApplicationIdentity: Hashable, Codable, Sendable {
    /// The reverse-DNS identifier from the bundle; shared by copies of the same app in different places.
    public let bundleIdentifier: String
    /// Filesystem location of the bundle; distinguishes copies that share a bundle identifier.
    public let path: String

    /// Creates an identity from the two parts that together make one installed copy unique.
    public init(bundleIdentifier: String, path: String) {
        self.bundleIdentifier = bundleIdentifier
        self.path = path
    }
}

/// An application found on disk, with the name shown to the user.
public struct InstalledApplication: Hashable, Sendable {
    /// Key under which launch history and scores are recorded for this app.
    public let identity: ApplicationIdentity
    /// Display name, also the text a query is matched against.
    public let name: String

    /// Creates an installed application from its identity and display name.
    public init(identity: ApplicationIdentity, name: String) {
        self.identity = identity
        self.name = name
    }
}
