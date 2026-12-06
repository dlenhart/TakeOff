import TakeOffCore

/// A queued icon and whether someone asked for it.
struct QueuedIcon: Equatable {
    let identity: ApplicationIdentity
    let isOnDemand: Bool
}

/// Icons waiting to load. Requested ("on demand") icons go before ones queued by `prepare`; no duplicates.
struct IconLoadQueue {
    private var onDemandIdentities: [ApplicationIdentity] = []
    private var preparedIdentities: [ApplicationIdentity] = []

    /// Everything queued, in load order.
    var identities: [ApplicationIdentity] { onDemandIdentities + preparedIdentities }

    var isEmpty: Bool { onDemandIdentities.isEmpty && preparedIdentities.isEmpty }

    var hasPreparedIdentities: Bool { !preparedIdentities.isEmpty }

    private func contains(_ identity: ApplicationIdentity) -> Bool { onDemandIdentities.contains(identity) || preparedIdentities.contains(identity) }

    func containsOnDemand(_ identity: ApplicationIdentity) -> Bool { onDemandIdentities.contains(identity) }

    /// Puts `identity` at the very front.
    mutating func enqueueOnDemand(_ identity: ApplicationIdentity) {
        guard !onDemandIdentities.contains(identity) else { return }
        preparedIdentities.removeAll { $0 == identity }
        onDemandIdentities.insert(identity, at: 0)
    }

    /// Replaces the prepared part, skipping repeats and anything already requested.
    mutating func replacePrepared(with identities: [ApplicationIdentity]) {
        var seen: Set<ApplicationIdentity> = []
        preparedIdentities = identities.filter { !onDemandIdentities.contains($0) && seen.insert($0).inserted }
    }

    /// Drops the prepared item furthest from loading.
    mutating func removeLastPrepared() {
        _ = preparedIdentities.popLast()
    }

    /// Puts an identity back at the front of its part of the queue.
    mutating func requeue(_ identity: ApplicationIdentity, isOnDemand: Bool) {
        guard !contains(identity) else { return }
        if isOnDemand { onDemandIdentities.insert(identity, at: 0) } else { preparedIdentities.insert(identity, at: 0) }
    }

    /// The next identity, and whether it was requested.
    mutating func removeNext() -> QueuedIcon? {
        if !onDemandIdentities.isEmpty { return QueuedIcon(identity: onDemandIdentities.removeFirst(), isOnDemand: true) }
        if !preparedIdentities.isEmpty { return QueuedIcon(identity: preparedIdentities.removeFirst(), isOnDemand: false) }
        return nil
    }
}
