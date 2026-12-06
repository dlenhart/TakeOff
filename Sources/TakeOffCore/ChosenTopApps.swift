import Foundation

/// Reconciles the user's stored top-app picks with the apps actually installed.
public enum ChosenTopApps {
    /// The most apps a user may pick.
    public static let limit = 10

    /// Maps stored picks to installed identities, in stored order, at most `limit`.
    ///
    /// A pick resolves to the installed app with the same identity; failing that, to the single installed
    /// app sharing its bundle identifier, so a moved app stays picked. No match, or several, drops the pick:
    /// guessing between copies would promote the wrong one. Picks resolving to the same app appear once.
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
