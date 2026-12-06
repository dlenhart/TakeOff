import TakeOffCore

/// The icons waiting to be loaded, in the order they will be taken.
///
/// Icons somebody asked for ("on demand") always go ahead of icons queued in bulk by `prepare`.
/// An identity appears at most once.
struct IconLoadQueue {
    private var onDemandIdentities: [ApplicationIdentity] = []
    private var preparedIdentities: [ApplicationIdentity] = []

    /// Every queued identity in the order it will be taken.
    var identities: [ApplicationIdentity] { onDemandIdentities + preparedIdentities }

    var isEmpty: Bool { onDemandIdentities.isEmpty && preparedIdentities.isEmpty }

    var hasPreparedIdentities: Bool { !preparedIdentities.isEmpty }

    private func contains(_ identity: ApplicationIdentity) -> Bool { onDemandIdentities.contains(identity) || preparedIdentities.contains(identity) }

    func containsOnDemand(_ identity: ApplicationIdentity) -> Bool { onDemandIdentities.contains(identity) }

    /// Puts `identity` at the very front, moving it up if it was queued in bulk.
    mutating func enqueueOnDemand(_ identity: ApplicationIdentity) {
        guard !onDemandIdentities.contains(identity) else { return }
        preparedIdentities.removeAll { $0 == identity }
        onDemandIdentities.insert(identity, at: 0)
    }

    /// Replaces the bulk part of the queue, keeping on-demand items first.
    ///
    /// Repeats, and identities already waiting on demand, are left out, so an identity stays in the queue once.
    mutating func replacePrepared(with identities: [ApplicationIdentity]) {
        var seen: Set<ApplicationIdentity> = []
        preparedIdentities = identities.filter { !onDemandIdentities.contains($0) && seen.insert($0).inserted }
    }

    /// Drops the last bulk item, the one furthest from being loaded.
    mutating func removeLastPrepared() {
        _ = preparedIdentities.popLast()
    }

    /// Puts an identity back at the front of its own part of the queue, so it is the next one taken from it.
    mutating func requeue(_ identity: ApplicationIdentity, isOnDemand: Bool) {
        guard !contains(identity) else { return }
        if isOnDemand { onDemandIdentities.insert(identity, at: 0) } else { preparedIdentities.insert(identity, at: 0) }
    }

    /// Takes the next identity, and says whether it was an on-demand one.
    mutating func removeNext() -> (identity: ApplicationIdentity, isOnDemand: Bool)? {
        if !onDemandIdentities.isEmpty { return (onDemandIdentities.removeFirst(), true) }
        if !preparedIdentities.isEmpty { return (preparedIdentities.removeFirst(), false) }
        return nil
    }
}
