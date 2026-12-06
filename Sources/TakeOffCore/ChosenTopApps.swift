import Foundation

/// Matches the user's saved top-app picks against what is installed.
public enum ChosenTopApps {
    /// The most apps a user can pick.
    public static let limit = 10

    /// The installed apps for the saved picks, in saved order, at most `limit`.
    ///
    /// A pick matches its exact identity, or else the one installed app with its bundle ID, so a moved app stays
    /// picked. With no match or several copies the pick is dropped rather than guessing.
    public static func resolve(
        _ storedPicks: [ApplicationIdentity],
        in applications: [InstalledApplication]
    ) -> [ApplicationIdentity] {
        let installedIdentities = Set(applications.map(\.identity))
        let identitiesByBundleIdentifier = Dictionary(grouping: applications.map(\.identity), by: \.bundleIdentifier)

        var resolved: [ApplicationIdentity] = []
        var resolvedIdentitiesSoFar: Set<ApplicationIdentity> = []
        for pick in storedPicks {
            guard let identity = installedIdentity(
                for: pick,
                installedIdentities: installedIdentities,
                identitiesByBundleIdentifier: identitiesByBundleIdentifier
            ) else { continue }
            guard resolvedIdentitiesSoFar.insert(identity).inserted else { continue }
            resolved.append(identity)
            if resolved.count == limit { break }
        }
        return resolved
    }

    private static func installedIdentity(
        for pick: ApplicationIdentity,
        installedIdentities: Set<ApplicationIdentity>,
        identitiesByBundleIdentifier: [String: [ApplicationIdentity]]
    ) -> ApplicationIdentity? {
        if installedIdentities.contains(pick) { return pick }
        guard let candidates = identitiesByBundleIdentifier[pick.bundleIdentifier], candidates.count == 1 else {
            return nil
        }
        return candidates[0]
    }
}
