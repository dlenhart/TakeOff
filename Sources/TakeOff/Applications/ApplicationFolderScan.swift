import CoreFoundation
import Foundation
import TakeOffCore

/// One pass over the application folders; a fresh value is made for every scan.
///
/// Rules: a root's direct children are level 1 and levels 1 to 3 are searched. Apps ("app" in any case)
/// are never entered, and neither is any other package. Hidden entries are skipped. Links to apps and
/// folders are followed but the listed path is kept. Each resolved path yields one entry, so the output
/// does not depend on the order the file system lists entries in.
struct ApplicationFolderScan {
    private static let maximumDepth = 3

    /// Where in the search an entry was met; decides which of several paths to one place is kept.
    private struct Location {
        let rootOrder: Int
        /// The level of the entries being examined (1 for a root's direct children).
        let depth: Int
        let isReachedThroughLink: Bool
        /// Resolved paths of the folders being searched above this point, to stop link cycles.
        let ancestorPaths: Set<String>

        func reached(throughLink isLink: Bool) -> Location {
            Location(rootOrder: rootOrder, depth: depth, isReachedThroughLink: isReachedThroughLink || isLink, ancestorPaths: ancestorPaths)
        }

        func descending(into resolvedPath: String) -> Location {
            Location(rootOrder: rootOrder, depth: depth + 1, isReachedThroughLink: isReachedThroughLink, ancestorPaths: ancestorPaths.union([resolvedPath]))
        }
    }

    /// What was found at one place, before duplicates are merged.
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

        /// Orders candidates for one resolved path; the smallest is kept.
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

    /// Runs the scan. Throws `CatalogError.unavailable` when no root could be read at all.
    mutating func run() throws -> CatalogSnapshot {
        var readableRootCount = 0
        for (rootOrder, root) in roots.enumerated() {
            let location = Location(rootOrder: rootOrder, depth: 1, isReachedThroughLink: false, ancestorPaths: [Self.resolvedPath(of: root)])
            let isPresent: Bool
            do {
                isPresent = try Self.isPresent(atPath: Self.path(of: root))
            } catch {
                add(root, as: .unreadable, at: location)
                continue
            }
            // A root that is not there (for example no ~/Applications yet) is normal, not a problem.
            guard isPresent else { continue }
            if scanFolder(root, at: location) { readableRootCount += 1 }
        }
        guard readableRootCount > 0 else { throw CatalogError.unavailable }

        for (index, application) in individualApplications.enumerated() {
            let location = Location(rootOrder: roots.count + index, depth: 0, isReachedThroughLink: false, ancestorPaths: [])
            examineApplication(application, resolvedURL: nil, at: location, isMissingReported: true)
        }
        return makeSnapshot()
    }

    /// Lists `folder` and examines its children; returns whether the folder itself could be listed.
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
            // Appended by hand: the URL-based listing rewrites the folder part of link entries
            // (for example /var to /private/var), which would change the listed path.
            examineChild(folder.appending(path: name, directoryHint: .notDirectory), at: location)
        }
        return true
    }

    private mutating func examineChild(_ child: URL, at location: Location) {
        guard !child.lastPathComponent.hasPrefix(".") else { return }
        let childPath = Self.path(of: child)
        let isApplication = child.pathExtension.lowercased() == "app"
        let isLink: Bool
        let resolvedURL: URL
        let isDirectory: Bool
        let isPackage: Bool
        do {
            isLink = try child.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true
            // A link's own hidden flag says nothing about what it points at (/Applications/Safari.app is a
            // flagged link to a visible app), so for links the target's flag decides instead.
            if !isLink, try Self.hasHiddenFlag(atPath: childPath) { return }
            if isLink, try !Self.isPresent(atPath: childPath) {
                // A dangling link has nothing to resolve to; only a missing app is worth reporting.
                if isApplication { add(child, as: .malformed, at: location.reached(throughLink: true), resolvedPath: childPath) }
                return
            }
            resolvedURL = child.resolvingSymlinksInPath()
            if isLink, try Self.hasHiddenFlag(atPath: Self.path(of: resolvedURL)) { return }
            let values = try resolvedURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            isDirectory = values.isDirectory == true
            isPackage = values.isPackage == true
        } catch let error where Self.isVanished(error) {
            // Removed between the listing and now: nothing is wrong, the entry is simply gone.
            return
        } catch {
            add(child, as: .unreadable, at: location)
            return
        }

        let childLocation = location.reached(throughLink: isLink)
        if isApplication {
            guard isDirectory else {
                reportMalformed(child, at: childLocation, resolvedPath: Self.path(of: resolvedURL), isMissingReported: false)
                return
            }
            examineApplication(child, resolvedURL: resolvedURL, at: childLocation, isMissingReported: false)
            return
        }

        guard isDirectory, !isPackage, location.depth < Self.maximumDepth else { return }
        let resolvedPath = Self.path(of: resolvedURL)
        // A link back into a folder already being searched would repeat the same folders without end.
        guard !location.ancestorPaths.contains(resolvedPath) else { return }
        _ = scanFolder(child, at: childLocation.descending(into: resolvedPath))
    }

    /// Reads an application, reporting it when unusable.
    ///
    /// `isMissingReported` is true for the individually named applications, whose absence is a problem; an
    /// app found by searching that is gone by now simply vanished, and is ignored.
    private mutating func examineApplication(_ application: URL, resolvedURL: URL?, at location: Location, isMissingReported: Bool) {
        let listedPath = Self.path(of: application)
        let isPresent: Bool
        do {
            isPresent = try Self.isPresent(atPath: listedPath)
        } catch {
            add(application, as: .unreadable, at: location)
            return
        }
        guard isPresent else {
            if isMissingReported { add(application, as: .malformed, at: location, resolvedPath: listedPath) }
            return
        }
        let resolvedPath = Self.path(of: resolvedURL ?? application.resolvingSymlinksInPath())
        guard let installed = readApplication(at: application) else {
            reportMalformed(application, at: location, resolvedPath: resolvedPath, isMissingReported: isMissingReported)
            return
        }
        add(application, as: .application(installed), at: location, resolvedPath: resolvedPath)
    }

    /// Reports an unusable app, unless it has vanished since it was listed (then nothing is wrong);
    /// an individually named app that has vanished is reported, as its absence is a problem.
    private mutating func reportMalformed(_ application: URL, at location: Location, resolvedPath: String, isMissingReported: Bool) {
        do {
            guard try Self.isPresent(atPath: Self.path(of: application)) else {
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

    /// The application at `url`, or nil when it cannot be used: no readable Info.plist, no usable identity, or no name.
    ///
    /// The identifier is read straight from the Info.plist: `Bundle(url:)` keeps what it read first for
    /// the life of the process, so a bundle that was repaired or updated would stay broken or stale.
    private func readApplication(at url: URL) -> InstalledApplication? {
        guard let information = CFBundleCopyInfoDictionaryInDirectory(url as CFURL) as? [String: Any] else { return nil }
        let path = Self.path(of: url)
        guard let bundleIdentifier = identifier(from: information, applicationPath: path, applicationURL: url) else { return nil }
        var name = displayName(path)
        if name.lowercased().hasSuffix(".app") { name.removeLast(".app".count) }
        guard !name.isEmpty else { return nil }
        return InstalledApplication(identity: ApplicationIdentity(bundleIdentifier: bundleIdentifier, path: path), name: name)
    }

    /// The real identifier, or (ADR 0004) `path:` plus the listed path for an app that has none but names an
    /// executable that exists. A colon cannot occur in a real identifier, so the two never collide.
    private func identifier(from information: [String: Any], applicationPath: String, applicationURL: URL) -> String? {
        if let bundleIdentifier = information["CFBundleIdentifier"] as? String, !bundleIdentifier.isEmpty { return bundleIdentifier }
        guard hasExistingExecutable(named: information["CFBundleExecutable"], in: applicationURL) else { return nil }
        return "path:" + applicationPath
    }

    /// Whether `value` is a plain file name of a regular file in the bundle's Contents/MacOS.
    private func hasExistingExecutable(named value: Any?, in applicationURL: URL) -> Bool {
        guard let name = value as? String, !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return false }
        let executablePath = Self.path(of: applicationURL) + "/Contents/MacOS/" + name
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: executablePath, isDirectory: &isDirectory) && !isDirectory.boolValue
    }

    /// Keeps the preferred candidate for each resolved path and sorts everything by path.
    private func makeSnapshot() -> CatalogSnapshot {
        var preferredByResolvedPath: [String: Candidate] = [:]
        for candidate in candidates {
            guard let existing = preferredByResolvedPath[candidate.resolvedPath] else {
                preferredByResolvedPath[candidate.resolvedPath] = candidate
                continue
            }
            if candidate.preference < existing.preference { preferredByResolvedPath[candidate.resolvedPath] = candidate }
        }

        var applications: [InstalledApplication] = []
        var malformedPaths: [String] = []
        var skippedPaths: [String] = []
        for candidate in preferredByResolvedPath.values {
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

    /// Whether something exists at `path`, following links. Only "nothing there" is false; any other
    /// failure to look (for example a folder that may not be searched) is thrown.
    private static func isPresent(atPath path: String) throws -> Bool {
        var information = stat()
        if stat(path, &information) == 0 { return true }
        let code = errno
        if code == ENOENT || code == ENOTDIR { return false }
        throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
    }

    /// Whether the item itself (not what a link points at) carries the hidden flag. This is the flag only:
    /// unlike `URLResourceValues.isHidden` it says nothing about a name that starts with a dot.
    private static func hasHiddenFlag(atPath path: String) throws -> Bool {
        var information = stat()
        guard lstat(path, &information) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return information.st_flags & UInt32(UF_HIDDEN) != 0
    }

    private static func isVanished(_ error: Error) -> Bool {
        if let posixError = error as? POSIXError { return posixError.code == .ENOENT }
        guard let cocoaError = error as? CocoaError else { return false }
        return cocoaError.code == .fileReadNoSuchFile || cocoaError.code == .fileNoSuchFile
    }

    /// The path without a trailing slash, which a URL made with a directory hint would otherwise add.
    private static func path(of url: URL) -> String {
        let path = url.path(percentEncoded: false)
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    private static func resolvedPath(of url: URL) -> String { path(of: url.resolvingSymlinksInPath()) }
}
