import Foundation

/// Filters applications by name prefix and owns the final ordering.
public enum NameMatcher {
    private enum MatchQuality: Int, Comparable {
        case nameStart = 0
        case laterWordStart = 1

        static func < (lhs: MatchQuality, rhs: MatchQuality) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    private struct Candidate {
        let application: InstalledApplication
        let foldedName: String
        let quality: MatchQuality
        let score: Double
        /// Index in the picks, nil when not picked.
        let priorityRank: Int?
    }

    /// Returns apps whose name, read from some word start, begins with the query.
    ///
    /// Case and diacritics are ignored independently of locale. An empty query returns every app.
    /// Order is match quality, picked before not, then among picks their position in `prioritizedIdentities`
    /// (usage does not reorder picks), then higher score, folded name, name, and path, which is total.
    /// Quality outranks priority so a picked app matching only a later word cannot beat a name-start match.
    public static func matches(
        query: String,
        in applications: [InstalledApplication],
        scores: [ApplicationIdentity: Double],
        prioritizedIdentities: [ApplicationIdentity] = []
    ) -> [InstalledApplication] {
        let priorityRanks = Dictionary(prioritizedIdentities.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let foldedQuery = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))

        let candidates: [Candidate] = applications.compactMap { application in
            let foldedName = fold(application.name)
            guard let quality = matchQuality(of: foldedQuery, in: foldedName) else { return nil }
            return Candidate(
                application: application,
                foldedName: foldedName,
                quality: quality,
                score: scores[application.identity] ?? 0,
                priorityRank: priorityRanks[application.identity]
            )
        }

        return candidates.sorted(by: isOrderedBefore).map(\.application)
    }

    private static func isOrderedBefore(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        if lhs.quality != rhs.quality { return lhs.quality < rhs.quality }
        if lhs.priorityRank != rhs.priorityRank {
            guard let lhsRank = lhs.priorityRank else { return false }
            guard let rhsRank = rhs.priorityRank else { return true }
            return lhsRank < rhsRank
        }
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.foldedName != rhs.foldedName { return lhs.foldedName < rhs.foldedName }
        if lhs.application.name != rhs.application.name { return lhs.application.name < rhs.application.name }
        return lhs.application.identity.path < rhs.application.identity.path
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func matchQuality(of foldedQuery: String, in foldedName: String) -> MatchQuality? {
        if foldedQuery.isEmpty || foldedName.hasPrefix(foldedQuery) { return .nameStart }

        var isAtWordStart = false
        var index = foldedName.startIndex
        while index < foldedName.endIndex {
            let character = foldedName[index]
            if isAtWordStart && foldedName[index...].hasPrefix(foldedQuery) { return .laterWordStart }
            isAtWordStart = !(character.isLetter || character.isNumber)
            index = foldedName.index(after: index)
        }
        return nil
    }
}
