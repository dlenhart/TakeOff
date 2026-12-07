import CoreFoundation
import Foundation
import TakeOffCore

/// One pass over the app folders; make a new one per scan.
///
/// Searches three levels below each root. Never enters packages (apps included), skips hidden entries, and follows
/// links while keeping the listed path. Each real location appears once, whatever order the folders list in.
struct ApplicationFolderScan {
    private static let maximumDepth = 3

    /// Where an entry was found; decides which of several paths to the same place wins.
    private struct Location {
        let rootOrder: Int
        /// 1 for a root's direct children.
        let depth: Int
        let isReachedThroughLink: Bool
        /// Real paths of the folders above, to stop link loops.
        let ancestorPaths: Set<String>

        func reached(throughLink isLink: Bool) -> Location {
            Location(rootOrder: rootOrder, depth: depth, isReachedThroughLink: isReachedThroughLink || isLink, ancestorPaths: ancestorPaths)
        }

        func descending(into resolvedPath: String) -> Location {
            Location(rootOrder: rootOrder, depth: depth + 1, isReachedThroughLink: isReachedThroughLink, ancestorPaths: ancestorPaths.union([resolvedPath]))
        }
    }

    /// What the file system says about one listed entry.
    private struct EntryFacts {
        let isLink: Bool
        /// Where the entry really is, after following links.
        let resolvedURL: URL
        let isDirectory: Bool
        let isPackage: Bool
    }

    /// What was found at one path, before duplicates are merged.
    private struct Candidate {
        enum Outcome {
            case application(InstalledApplication)
            case malformed
            case unreadable
        }

        let listedPath: String
        let resolvedPath: String
        let location: Location
        let outcome: Outcome

        /// The smallest wins when several paths lead to one place.
        var preference: (Int, Int, Int, String) {
            (location.isReachedThroughLink ? 1 : 0, location.rootOrder, location.depth, listedPath)
        }
    }

    private let roots: [URL]
    private let individualApplications: [URL]
    private let displayName: @Sendable (String) -> String
    private let fileManager = FileManager.default
    private var candidates: [Candidate] = []

    init(roots: [URL], individualApplications: [URL], displayName: @escaping @Sendable (String) -> String) {
        self.roots = roots
        self.individualApplications = individualApplications
        self.displayName = displayName
    }

    /// Runs the scan. Throws `CatalogError.unavailable` when no root can be read.
    mutating func run() throws -> CatalogSnapshot {
        var readableRootCount = 0
        for (rootOrder, root) in roots.enumerated() where scanRoot(root, order: rootOrder) {
            readableRootCount += 1
        }
        guard readableRootCount > 0 else { throw CatalogError.unavailable }
        examineIndividualApplications()
        return makeSnapshot()
    }

    /// Scans one root; returns whether it could be read. A missing root (say, no ~/Applications) is normal.
    private mutating func scanRoot(_ root: URL, order rootOrder: Int) -> Bool {
        let location = Location(rootOrder: rootOrder, depth: 1, isReachedThroughLink: false, ancestorPaths: [Self.resolvedPath(of: root)])
        do {
            guard try FileStatus.isPresent(atPath: Self.path(of: root)) else { return false }
        } catch {
            add(root, as: .unreadable, at: location)
            return false
        }
        return scanFolder(root, at: location)
    }

    private mutating func examineIndividualApplications() {
        for (index, application) in individualApplications.enumerated() {
            let location = Location(rootOrder: roots.count + index, depth: 0, isReachedThroughLink: false, ancestorPaths: [])
            examineApplication(application, resolvedURL: nil, at: location, isMissingReported: true)
        }
    }

    /// Examines the folder's children; returns false if it couldn't be listed.
    private mutating func scanFolder(_ folder: URL, at location: Location) -> Bool {
        let names: [String]
        do {
            names = try fileManager.contentsOfDirectory(atPath: Self.path(of: folder))
        } catch let error where Self.isVanished(error) {
            return false
        } catch {
            add(folder, as: .unreadable, at: location)
            return false
        }
        for name in names {
            // Built by hand because the URL listing rewrites linked folders (/var to /private/var).
            examineChild(folder.appending(path: name, directoryHint: .notDirectory), at: location)
        }
        return true
    }

    private mutating func examineChild(_ child: URL, at location: Location) {
        guard !child.lastPathComponent.hasPrefix(".") else { return }
        let isApplication = child.pathExtension.lowercased() == AppConstants.Bundles.applicationExtension
        guard let facts = readFacts(of: child, isApplication: isApplication, at: location) else { return }
        let childLocation = location.reached(throughLink: facts.isLink)
        if isApplication {
            examineApplicationEntry(child, facts: facts, at: childLocation)
            return
        }
        descendIfSearchable(child, facts: facts, at: childLocation)
    }

    /// The entry's facts, or nil to skip it: hidden, vanished, a dangling link, or unreadable (the last two reported).
    private mutating func readFacts(of child: URL, isApplication: Bool, at location: Location) -> EntryFacts? {
        let childPath = Self.path(of: child)
        do {
            let isLink = try child.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true
            // For a link, check the target's hidden flag: /Applications/Safari.app is a hidden link to a visible app.
            if !isLink, try Self.hasHiddenFlag(atPath: childPath) { return nil }
            if isLink, try !FileStatus.isPresent(atPath: childPath) {
                // A dangling link: only worth reporting if it was meant to be an app.
                if isApplication { add(child, as: .malformed, at: location.reached(throughLink: true), resolvedPath: childPath) }
                return nil
            }
            let resolvedURL = child.resolvingSymlinksInPath()
            if isLink, try Self.hasHiddenFlag(atPath: Self.path(of: resolvedURL)) { return nil }
            let values = try resolvedURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return EntryFacts(
                isLink: isLink, resolvedURL: resolvedURL, isDirectory: values.isDirectory == true, isPackage: values.isPackage == true)
        } catch let error where Self.isVanished(error) {
            // Deleted since the listing; nothing to report.
            return nil
        } catch {
            add(child, as: .unreadable, at: location)
            return nil
        }
    }

    private mutating func examineApplicationEntry(_ child: URL, facts: EntryFacts, at location: Location) {
        guard facts.isDirectory else {
            reportMalformed(child, at: location, resolvedPath: Self.path(of: facts.resolvedURL), isMissingReported: false)
            return
        }
        examineApplication(child, resolvedURL: facts.resolvedURL, at: location, isMissingReported: false)
    }

    private mutating func descendIfSearchable(_ child: URL, facts: EntryFacts, at location: Location) {
        guard facts.isDirectory, !facts.isPackage, location.depth < Self.maximumDepth else { return }
        let resolvedPath = Self.path(of: facts.resolvedURL)
        // A link back up the tree would loop forever.
        guard !location.ancestorPaths.contains(resolvedPath) else { return }
        _ = scanFolder(child, at: location.descending(into: resolvedPath))
    }

    /// Reads an app, reporting it if unusable. `isMissingReported` is true for apps named outright (like Finder),
    /// whose absence is a problem; a searched app that has since vanished is ignored.
    private mutating func examineApplication(_ application: URL, resolvedURL: URL?, at location: Location, isMissingReported: Bool) {
        let listedPath = Self.path(of: application)
        let isPresent: Bool
        do {
            isPresent = try FileStatus.isPresent(atPath: listedPath)
        } catch {
            add(application, as: .unreadable, at: location)
            return
        }
        guard isPresent else {
            if isMissingReported { add(application, as: .malformed, at: location, resolvedPath: listedPath) }
            return
        }
        let resolvedPath = Self.path(of: resolvedURL ?? application.resolvingSymlinksInPath())
        examinePresentApplication(application, resolvedPath: resolvedPath, at: location, isMissingReported: isMissingReported)
    }

    /// Lists a present app, reports it if unusable, or leaves it out if `HiddenApplicationRule` hides it.
    private mutating func examinePresentApplication(
        _ application: URL, resolvedPath: String, at location: Location, isMissingReported: Bool
    ) {
        guard let information = Self.readInformation(at: application) else {
            reportMalformed(application, at: location, resolvedPath: resolvedPath, isMissingReported: isMissingReported)
            return
        }
        // Checked before validity: hidden apps are left out on purpose, so even a broken one isn't reported.
        let name = applicationName(at: application)
        guard !HiddenApplicationRule.isHidden(name: name, information: information) else { return }
        guard let installed = readApplication(at: application, name: name, information: information) else {
            reportMalformed(application, at: location, resolvedPath: resolvedPath, isMissingReported: isMissingReported)
            return
        }
        add(application, as: .application(installed), at: location, resolvedPath: resolvedPath)
    }

    /// Reports an unusable app, unless it has simply vanished (and wasn't named outright).
    private mutating func reportMalformed(_ application: URL, at location: Location, resolvedPath: String, isMissingReported: Bool) {
        do {
            guard try FileStatus.isPresent(atPath: Self.path(of: application)) else {
                if isMissingReported { add(application, as: .malformed, at: location, resolvedPath: resolvedPath) }
                return
            }
        } catch {
            add(application, as: .unreadable, at: location)
            return
        }
        add(application, as: .malformed, at: location, resolvedPath: resolvedPath)
    }

    private mutating func add(_ url: URL, as outcome: Candidate.Outcome, at location: Location, resolvedPath: String? = nil) {
        candidates.append(Candidate(
            listedPath: Self.path(of: url), resolvedPath: resolvedPath ?? Self.resolvedPath(of: url),
            location: location, outcome: outcome))
    }

    /// The app's Info.plist, or nil if unreadable.
    /// Read directly because `Bundle(url:)` caches for the life of the process, hiding updates.
    private static func readInformation(at url: URL) -> [String: Any]? {
        CFBundleCopyInfoDictionaryInDirectory(url as CFURL) as? [String: Any]
    }

    /// The name shown for the app at `url`, without a trailing ".app".
    private func applicationName(at url: URL) -> String {
        var name = displayName(Self.path(of: url))
        let applicationSuffix = "." + AppConstants.Bundles.applicationExtension
        if name.lowercased().hasSuffix(applicationSuffix) { name.removeLast(applicationSuffix.count) }
        return name
    }

    /// The app at `url` named `name`, or nil without an identity or name.
    private func readApplication(at url: URL, name: String, information: [String: Any]) -> InstalledApplication? {
        let path = Self.path(of: url)
        guard let bundleIdentifier = identifier(from: information, applicationPath: path, applicationURL: url) else { return nil }
        guard !name.isEmpty else { return nil }
        return InstalledApplication(identity: ApplicationIdentity(bundleIdentifier: bundleIdentifier, path: path), name: name)
    }

    /// The bundle ID, or `path:` plus the path for an app without one that has a real executable (ADR 0004).
    /// Real bundle IDs can't contain a colon, so the two never collide.
    private func identifier(from information: [String: Any], applicationPath: String, applicationURL: URL) -> String? {
        if let bundleIdentifier = information[AppConstants.InfoPlistKeys.bundleIdentifier] as? String, !bundleIdentifier.isEmpty { return bundleIdentifier }
        guard hasExistingExecutable(named: information[AppConstants.InfoPlistKeys.executable], in: applicationURL) else { return nil }
        return AppConstants.Bundles.pathIdentifierPrefix + applicationPath
    }

    /// Whether `value` names a regular file in Contents/MacOS.
    private func hasExistingExecutable(named value: Any?, in applicationURL: URL) -> Bool {
        guard let name = value as? String, !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return false }
        let executablePath = Self.path(of: applicationURL) + AppConstants.Bundles.executableFolderSubpath + name
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: executablePath, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    /// Keeps the winning candidate per real path, sorted by path.
    private func makeSnapshot() -> CatalogSnapshot {
        var applications: [InstalledApplication] = []
        var malformedPaths: [String] = []
        var skippedPaths: [String] = []
        for candidate in preferredCandidates() {
            switch candidate.outcome {
            case .application(let application): applications.append(application)
            case .malformed: malformedPaths.append(candidate.listedPath)
            case .unreadable: skippedPaths.append(candidate.listedPath)
            }
        }
        return CatalogSnapshot(
            applications: applications.sorted { $0.identity.path < $1.identity.path },
            skippedLocations: skippedPaths.sorted(),
            malformedBundles: malformedPaths.sorted())
    }

    /// One candidate per real path: the one with the smallest `preference`.
    private func preferredCandidates() -> Dictionary<String, Candidate>.Values {
        var preferredByResolvedPath: [String: Candidate] = [:]
        for candidate in candidates {
            if let existing = preferredByResolvedPath[candidate.resolvedPath], existing.preference <= candidate.preference { continue }
            preferredByResolvedPath[candidate.resolvedPath] = candidate
        }
        return preferredByResolvedPath.values
    }

    /// The item's own hidden flag, not following links. Unlike `isHidden`, ignores leading dots.
    private static func hasHiddenFlag(atPath path: String) throws -> Bool {
        var information = stat()
        guard lstat(path, &information) == 0 else { throw POSIXError.fromCode() }
        return information.st_flags & UInt32(UF_HIDDEN) != 0
    }

    private static func isVanished(_ error: Error) -> Bool {
        if let posixError = error as? POSIXError { return posixError.code == .ENOENT }
        guard let cocoaError = error as? CocoaError else { return false }
        return cocoaError.code == .fileReadNoSuchFile || cocoaError.code == .fileNoSuchFile
    }

    /// The path without the trailing slash a directory URL adds.
    private static func path(of url: URL) -> String {
        let path = url.path(percentEncoded: false)
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func resolvedPath(of url: URL) -> String { path(of: url.resolvingSymlinksInPath()) }
}
