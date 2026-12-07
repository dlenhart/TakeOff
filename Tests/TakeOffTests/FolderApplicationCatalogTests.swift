import Foundation
import Synchronization
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct FolderApplicationCatalogTests {
    /// Stands in for `FileManager.displayName`, which would register fabricated bundles with Launch Services.
    nonisolated static let fileNameAsDisplayName: @Sendable (String) -> String = { URL(filePath: $0).lastPathComponent }

    private func scan(
        _ tree: TemporaryDirectory, roots: [String] = ["Root"], individuals: [URL] = [],
        displayName: @escaping @Sendable (String) -> String = FolderApplicationCatalogTests.fileNameAsDisplayName
    ) async throws -> CatalogSnapshot {
        let catalog = FolderApplicationCatalog(
            roots: roots.map { tree.url.appending(path: $0, directoryHint: .isDirectory) }, individualApplications: individuals,
            displayName: displayName)
        return try await catalog.loadApplications()
    }

    private func paths(_ snapshot: CatalogSnapshot) -> [String] { snapshot.applications.map(\.identity.path) }

    // MARK: Finding apps

    @Test func findsAnApplicationAtEachSearchedLevel() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/One.app")
        try tree.makeApplication("Root/Utilities/Two.app")
        try tree.makeApplication("Root/Utilities/More/Three.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/One.app"), tree.path("Root/Utilities/More/Three.app"), tree.path("Root/Utilities/Two.app")])
        #expect(snapshot.skippedLocations.isEmpty)
        #expect(snapshot.malformedBundles.isEmpty)
    }

    @Test func leavesOutUninstallersAndBackgroundOnlyHelpersWithoutReportingThem() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Keep.app", bundleIdentifier: "test.keep")
        try tree.makeApplication("Root/Vendor/Uninstall Vendor.app", bundleIdentifier: "test.uninstall")
        try tree.makeScriptApplication("Root/Vendor/Helper.app", executable: "Helper", extraInformation: ["LSBackgroundOnly": true])
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Keep.app")])
        #expect(snapshot.malformedBundles.isEmpty)
        #expect(snapshot.skippedLocations.isEmpty)
    }

    @Test func aBrokenUninstallerIsLeftOutWithoutBeingReportedAsMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Uninstall Broken.app", bundleIdentifier: nil)
        try tree.makeApplication("Root/Broken.app", bundleIdentifier: nil)
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.isEmpty)
        #expect(snapshot.malformedBundles == [tree.path("Root/Broken.app")])
    }

    @Test func doesNotSearchBelowThreeLevels() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/a/b/Third.app")
        try tree.makeApplication("Root/a/b/c/Fourth.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/a/b/Third.app")])
    }

    @Test func namesAndIdentifiersComeFromTheBundle() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Fancy Tool.app", bundleIdentifier: "test.fancy")
        let snapshot = try await scan(tree)
        let application = try #require(snapshot.applications.first)
        #expect(application.name == "Fancy Tool")
        #expect(application.identity == ApplicationIdentity(bundleIdentifier: "test.fancy", path: tree.path("Root/Fancy Tool.app")))
    }

    @Test func extensionMatchesInAnyCase() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Loud.APP")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Loud.APP")])
        #expect(try #require(snapshot.applications.first).name == "Loud")
    }

    @Test func neverEntersAnApplication() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Outer.app")
        try tree.makeApplication("Root/Outer.app/Contents/Helpers/Inner.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Outer.app")])
    }

    @Test func neverEntersAPackageThatIsNotAnApplication() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Plugin.bundle/Hidden.app")
        try tree.makeApplication("Root/Visible.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Visible.app")])
    }

    @Test func skipsHiddenEntries() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/.Secret.app")
        try tree.makeApplication("Root/.hidden-folder/Inside.app")
        try tree.makeApplication("Root/Shown.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Shown.app")])
    }

    @Test func resultIsSortedByPathAcrossRoots() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Second/Alpha.app")
        try tree.makeApplication("First/Zulu.app")
        try tree.makeApplication("First/Mike.app")
        let snapshot = try await scan(tree, roots: ["Second", "First"])
        #expect(paths(snapshot) == [tree.path("First/Mike.app"), tree.path("First/Zulu.app"), tree.path("Second/Alpha.app")])
    }

    @Test func includesIndividualApplications() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Listed.app")
        let outside = try tree.makeApplication("Elsewhere/Single.app", bundleIdentifier: "test.single")
        let snapshot = try await scan(tree, individuals: [outside])
        #expect(paths(snapshot) == [tree.path("Elsewhere/Single.app"), tree.path("Root/Listed.app")])
    }

    @Test func aMissingIndividualApplicationIsMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Listed.app")
        let missing = tree.url.appending(path: "Elsewhere/Gone.app", directoryHint: .isDirectory)
        let snapshot = try await scan(tree, individuals: [missing])
        #expect(snapshot.malformedBundles == [tree.path("Elsewhere/Gone.app")])
        #expect(snapshot.skippedLocations.isEmpty)
    }

    // MARK: Links and duplicates

    @Test func aLinkToAnApplicationKeepsItsListedPath() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Outside/Real.app", bundleIdentifier: "test.real")
        try tree.makeLink("Root/Shortcut.app", to: target)
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Shortcut.app")])
        #expect(try #require(snapshot.applications.first).identity.bundleIdentifier == "test.real")
    }

    @Test func aLinkToAFolderIsFollowedAndKeepsTheListedPath() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let folder = try tree.makeFolder("Outside/Suite")
        try tree.makeApplication("Outside/Suite/Inside.app")
        try tree.makeLink("Root/Suite", to: folder)
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Suite/Inside.app")])
    }

    @Test func aLinkAndItsTargetTogetherYieldOneEntryPreferringTheTarget() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Root/Zulu.app")
        // The link sorts first, so only the preference for non-link paths can pick the target.
        try tree.makeLink("Root/Alpha.app", to: target)
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Zulu.app")])
    }

    @Test func aTargetInALaterRootBeatsALinkInAnEarlierRoot() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Later/Real.app")
        try tree.makeLink("Earlier/Link.app", to: target)
        let snapshot = try await scan(tree, roots: ["Earlier", "Later"])
        #expect(paths(snapshot) == [tree.path("Later/Real.app")])
    }

    @Test func twoLinksToOneTargetKeepTheFirstInRootThenPathOrder() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Outside/Real.app")
        try tree.makeLink("Second/Aardvark.app", to: target)
        try tree.makeLink("First/Zebra.app", to: target)
        try tree.makeLink("First/Yak.app", to: target)
        let snapshot = try await scan(tree, roots: ["First", "Second"])
        #expect(paths(snapshot) == [tree.path("First/Yak.app")])
    }

    @Test func twoDifferentAppsWithOneBundleIdentifierStaySeparate() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Copy One.app", bundleIdentifier: "test.same")
        try tree.makeApplication("Root/Copy Two.app", bundleIdentifier: "test.same")
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.count == 2)
        #expect(Set(snapshot.applications.map(\.identity.bundleIdentifier)) == ["test.same"])
    }

    @Test func aCycleOfFolderLinksTerminatesAndFindsEachAppOnce() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let root = try tree.makeFolder("Root")
        try tree.makeApplication("Root/Sub/Only.app")
        try tree.makeLink("Root/Sub/BackToRoot", to: root)
        try tree.makeLink("Root/SelfLoop", to: tree.url.appending(path: "Root/Sub", directoryHint: .isDirectory))
        let snapshot = try await scan(tree)
        // Reached by the real folder and through the link to it; the real path wins.
        #expect(paths(snapshot) == [tree.path("Root/Sub/Only.app")])
    }


    @Test func anEntryWithTheHiddenFlagIsSkippedEvenWithoutADotName() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        var flagged = try tree.makeApplication("Root/Flagged.app")
        var values = URLResourceValues()
        values.isHidden = true
        try flagged.setResourceValues(values)
        try tree.makeApplication("Root/Shown.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Shown.app")])
    }

    @Test func aBundleWhoseNameComesBackEmptyIsMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Nameless.app")
        try tree.makeApplication("Root/Named.app")
        let snapshot = try await scan(tree, displayName: { $0.hasSuffix("Nameless.app") ? ".app" : URL(filePath: $0).lastPathComponent })
        #expect(snapshot.malformedBundles == [tree.path("Root/Nameless.app")])
        #expect(paths(snapshot) == [tree.path("Root/Named.app")])
    }

    @Test func aBundleThatWasMalformedIsFoundOnceItIsCompletedByTheSameCatalog() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Unfinished.app", bundleIdentifier: nil)
        let catalog = FolderApplicationCatalog(
            roots: [tree.url.appending(path: "Root", directoryHint: .isDirectory)], individualApplications: [],
            displayName: Self.fileNameAsDisplayName)
        let before = try await catalog.loadApplications()
        #expect(before.malformedBundles == [tree.path("Root/Unfinished.app")])

        try tree.writeInfo(of: "Root/Unfinished.app", bundleIdentifier: "test.finished")
        let after = try await catalog.loadApplications()
        #expect(after.malformedBundles.isEmpty)
        #expect(try #require(after.applications.first).identity.bundleIdentifier == "test.finished")
    }

    @Test func aChangedBundleIdentifierIsSeenByTheSameCatalog() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Changing.app", bundleIdentifier: "test.before")
        let catalog = FolderApplicationCatalog(
            roots: [tree.url.appending(path: "Root", directoryHint: .isDirectory)], individualApplications: [],
            displayName: Self.fileNameAsDisplayName)
        let before = try await catalog.loadApplications()
        #expect(try #require(before.applications.first).identity.bundleIdentifier == "test.before")

        try tree.writeInfo(of: "Root/Changing.app", bundleIdentifier: "test.after")
        let after = try await catalog.loadApplications()
        #expect(try #require(after.applications.first).identity.bundleIdentifier == "test.after")
    }

    @Test func anUnreadableFolderReachedByALinkAndDirectlyIsNamedOnce() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let locked = try tree.makeFolder("Root/Locked")
        try tree.makeLink("Root/Alias", to: locked)
        try tree.makeApplication("Root/Fine.app")
        try tree.setPermissions(0o000, of: locked)
        let snapshot = try await scan(tree)
        #expect(snapshot.skippedLocations == [tree.path("Root/Locked")])
    }

    @Test func aLinkWhoseTargetCannotBeCheckedIsSkippedNotMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let locked = try tree.makeFolder("Root/Locked")
        try tree.makeApplication("Root/Locked/Inside.app")
        try tree.makeLink("Root/Alias.app", to: tree.url.appending(path: "Root/Locked/Inside.app"))
        try tree.setPermissions(0o000, of: locked)
        let snapshot = try await scan(tree)
        #expect(snapshot.skippedLocations.contains(tree.path("Root/Alias.app")))
        #expect(snapshot.malformedBundles.isEmpty)
    }

    @Test func aRootThatCannotBeCheckedIsSkippedBesideAReadableOne() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let locked = try tree.makeFolder("Locked")
        try tree.makeFolder("Locked/Inner")
        try tree.makeApplication("Open/Fine.app")
        try tree.setPermissions(0o000, of: locked)
        let snapshot = try await scan(tree, roots: ["Locked/Inner", "Open"])
        #expect(snapshot.skippedLocations == [tree.path("Locked/Inner")])
        #expect(paths(snapshot) == [tree.path("Open/Fine.app")])
    }

    // MARK: Apps without a bundle identifier (ADR 0004)

    @Test func anAppWithoutAnIdentifierThatNamesAnExistingExecutableIsIncludedWithAPathIdentifier() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication("Root/Game.app", executable: "launcher")
        let snapshot = try await scan(tree)
        let application = try #require(snapshot.applications.first)
        #expect(application.identity == ApplicationIdentity(bundleIdentifier: "path:" + tree.path("Root/Game.app"), path: tree.path("Root/Game.app")))
        #expect(snapshot.malformedBundles.isEmpty)
    }

    @Test func anEmptyOrNonTextIdentifierCountsAsMissing() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication("Root/Empty.app", executable: "run", extraInformation: ["CFBundleIdentifier": ""])
        try tree.makeScriptApplication("Root/Number.app", executable: "run", extraInformation: ["CFBundleIdentifier": 42])
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.map(\.identity.bundleIdentifier) == ["path:" + tree.path("Root/Empty.app"), "path:" + tree.path("Root/Number.app")])
    }

    @Test func anAppWithARealIdentifierIsUnchangedEvenIfItsExecutableIsMissing() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication(
            "Root/Real.app", executable: "gone", createsExecutableFile: false, extraInformation: ["CFBundleIdentifier": "test.real"])
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.map(\.identity.bundleIdentifier) == ["test.real"])
    }

    @Test func appsWithoutAnIdentifierThatCannotBeRunAreStillMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication("Root/NoExecutableKey.app", executable: nil)
        try tree.makeScriptApplication("Root/EmptyExecutable.app", executable: "")
        try tree.makeScriptApplication("Root/ExecutableMissing.app", executable: "absent", createsExecutableFile: false)
        try tree.makeScriptApplication("Root/ExecutableIsFolder.app", executable: "folder", createsExecutableFile: false)
        try tree.makeFolder("Root/ExecutableIsFolder.app/Contents/MacOS/folder")
        try tree.makeScriptApplication("Root/NotText.app", executable: "run", extraInformation: ["CFBundleExecutable": 7])
        try tree.makeFolder("Root/NoPlist.app")
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.isEmpty)
        #expect(snapshot.malformedBundles == [
            "EmptyExecutable", "ExecutableIsFolder", "ExecutableMissing", "NoExecutableKey", "NoPlist", "NotText",
        ].map { tree.path("Root/\($0).app") })
    }

    @Test(arguments: ["../outside", "sub/run", ".", "..", "/bin/sh"])
    func anExecutableThatIsNotAPlainFileNameIsRejected(executable: String) async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        // The named file really exists, so only the shape of the name can make this malformed.
        try tree.makeScriptApplication("Root/Tricky.app", executable: executable, createsExecutableFile: false)
        try Data("#!/bin/sh\n".utf8).write(to: tree.url.appending(path: "Root/Tricky.app/Contents/outside"))
        try makeFile("Root/Tricky.app/Contents/MacOS/sub/run", in: tree)
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.isEmpty)
        #expect(snapshot.malformedBundles == [tree.path("Root/Tricky.app")])
    }

    private func makeFile(_ relativePath: String, in tree: TemporaryDirectory) throws {
        let file = tree.url.appending(path: relativePath, directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: file)
    }

    @Test func twoAppsWithoutIdentifiersGetDifferentIdentifiers() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication("Root/One.app", executable: "run")
        try tree.makeScriptApplication("Root/Two.app", executable: "run")
        let snapshot = try await scan(tree)
        #expect(Set(snapshot.applications.map(\.identity.bundleIdentifier)).count == 2)
    }

    @Test func anAppWithoutAnIdentifierReachedOnlyThroughALinkUsesTheListedPath() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeScriptApplication("Outside/Real.app", executable: "run")
        try tree.makeLink("Root/Alias.app", to: target)
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.map(\.identity.bundleIdentifier) == ["path:" + tree.path("Root/Alias.app")])
    }

    @Test func anAppThatGainsAnIdentifierIsSeenWithItByTheSameCatalog() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeScriptApplication("Root/Growing.app", executable: "run")
        let catalog = FolderApplicationCatalog(
            roots: [tree.url.appending(path: "Root", directoryHint: .isDirectory)], individualApplications: [],
            displayName: Self.fileNameAsDisplayName)
        let before = try await catalog.loadApplications()
        #expect(try #require(before.applications.first).identity.bundleIdentifier == "path:" + tree.path("Root/Growing.app"))

        try tree.makeScriptApplication("Root/Growing.app", executable: "run", extraInformation: ["CFBundleIdentifier": "test.grown"])
        let after = try await catalog.loadApplications()
        #expect(try #require(after.applications.first).identity.bundleIdentifier == "test.grown")
    }

    @Test func foldersLinkingToAnAncestorAndToEachOtherFinishWithOneEntryPerApp() async throws {
        // This checks the output only. It cannot catch removal of the cycle guard: the depth limit and the
        // merging by resolved path would still produce this result, only with more work.
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let root = try tree.makeFolder("Root")
        let first = try tree.makeFolder("Root/First")
        let second = try tree.makeFolder("Root/Second")
        try tree.makeApplication("Root/First/One.app")
        try tree.makeApplication("Root/Second/Two.app")
        try tree.makeLink("Root/First/ToRoot", to: root)
        try tree.makeLink("Root/First/ToSecond", to: second)
        try tree.makeLink("Root/Second/ToFirst", to: first)
        try tree.makeLink("Root/Second/ToRoot", to: root)
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/First/One.app"), tree.path("Root/Second/Two.app")])
        #expect(snapshot.skippedLocations.isEmpty && snapshot.malformedBundles.isEmpty)
    }

    // MARK: Hidden flags and links

    @Test func aLinkWithTheHiddenFlagToAVisibleAppIsListed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Outside/Visible.app")
        try tree.makeLink("Root/Safari.app", to: target)
        #expect(try tree.setHiddenFlag(onLinkAt: "Root/Safari.app"))
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Safari.app")])
    }

    @Test func aLinkToAnAppWithTheHiddenFlagIsSkippedWhetherOrNotTheLinkIsFlagged() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Outside/Secret.app")
        #expect(try tree.setHiddenFlag(onItemAt: "Outside/Secret.app"))
        try tree.makeLink("Root/Plain.app", to: target)
        try tree.makeLink("Root/Flagged.app", to: target)
        #expect(try tree.setHiddenFlag(onLinkAt: "Root/Flagged.app"))
        try tree.makeApplication("Root/Shown.app")
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Shown.app")])
        #expect(snapshot.malformedBundles.isEmpty)
    }

    @Test func aLinkWithTheHiddenFlagToAVisibleFolderIsSearched() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let folder = try tree.makeFolder("Outside/Suite")
        try tree.makeApplication("Outside/Suite/Inside.app")
        try tree.makeLink("Root/Suite", to: folder)
        #expect(try tree.setHiddenFlag(onLinkAt: "Root/Suite"))
        let snapshot = try await scan(tree)
        #expect(paths(snapshot) == [tree.path("Root/Suite/Inside.app")])
    }

    @Test func aDotNamedLinkIsStillSkipped() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let target = try tree.makeApplication("Outside/Visible.app")
        try tree.makeLink("Root/.Hidden.app", to: target)
        let snapshot = try await scan(tree)
        #expect(snapshot.applications.isEmpty)
    }

    // MARK: Problems

    @Test func aBundleWithoutAnIdentifierIsMalformedNotSkipped() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/NoId.app", bundleIdentifier: nil)
        try tree.makeApplication("Root/Fine.app")
        let snapshot = try await scan(tree)
        #expect(snapshot.malformedBundles == [tree.path("Root/NoId.app")])
        #expect(snapshot.skippedLocations.isEmpty)
        #expect(paths(snapshot) == [tree.path("Root/Fine.app")])
    }

    @Test func aDanglingApplicationLinkIsMalformed() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeLink("Root/Broken.app", to: tree.url.appending(path: "Nowhere.app"))
        try tree.makeApplication("Root/Fine.app")
        let snapshot = try await scan(tree)
        #expect(snapshot.malformedBundles == [tree.path("Root/Broken.app")])
        #expect(snapshot.skippedLocations.isEmpty)
        #expect(paths(snapshot) == [tree.path("Root/Fine.app")])
    }

    @Test func anUnreadableNestedFolderIsSkippedAndTheRestIsStillReturned() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Fine.app")
        let locked = try tree.makeFolder("Root/Group/Locked")
        try tree.makeApplication("Root/Group/Locked/Hidden.app")
        try tree.makeApplication("Root/Group/Open.app")
        try tree.setPermissions(0o000, of: locked)
        let snapshot = try await scan(tree)
        #expect(snapshot.skippedLocations == [tree.path("Root/Group/Locked")])
        #expect(paths(snapshot) == [tree.path("Root/Fine.app"), tree.path("Root/Group/Open.app")])
    }

    @Test func anUnreadableRootBesideAReadableOneIsSkippedAndTheReadableOneIsStillReturned() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let locked = try tree.makeFolder("Locked")
        try tree.makeApplication("Open/Fine.app")
        try tree.setPermissions(0o000, of: locked)
        let snapshot = try await scan(tree, roots: ["Locked", "Open"])
        #expect(snapshot.skippedLocations == [tree.path("Locked")])
        #expect(paths(snapshot) == [tree.path("Open/Fine.app")])
    }

    @Test func aMissingRootIsNormalAndNotReported() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Open/Fine.app")
        let snapshot = try await scan(tree, roots: ["Absent", "Open"])
        #expect(snapshot.skippedLocations.isEmpty)
        #expect(snapshot.malformedBundles.isEmpty)
        #expect(paths(snapshot) == [tree.path("Open/Fine.app")])
    }

    @Test func throwsUnavailableWhenEveryRootIsUnreadable() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let first = try tree.makeFolder("First")
        let second = try tree.makeFolder("Second")
        try tree.setPermissions(0o000, of: first)
        try tree.setPermissions(0o000, of: second)
        await #expect(throws: CatalogError.unavailable) { try await scan(tree, roots: ["First", "Second", "Absent"]) }
    }

    @Test func throwsUnavailableWhenNoRootExists() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        await #expect(throws: CatalogError.unavailable) { try await scan(tree, roots: ["Absent"]) }
    }

    // MARK: Where scanning runs

    @Test func scansRunOffTheMainThread() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        try tree.makeApplication("Root/Fine.app")
        let observedMainThreadValues = Mutex<[Bool]>([])
        let catalog = FolderApplicationCatalog(
            roots: [tree.url.appending(path: "Root", directoryHint: .isDirectory)], individualApplications: [], displayName: Self.fileNameAsDisplayName,
            onScanStart: { observedMainThreadValues.withLock { $0.append(Thread.isMainThread) } })
        _ = try await catalog.loadApplications()
        #expect(observedMainThreadValues.withLock { $0 } == [false])
    }

    @Test func standardCatalogNamesExactlyTheDocumentedFolders() {
        // Only configuration is inspected: scanning the real application folders is not allowed in tests.
        let standard = FolderApplicationCatalog.standard
        #expect(standard.roots.map(\.path) == [
            "/Applications", "/System/Applications", FileManager.default.homeDirectoryForCurrentUser.path + "/Applications",
        ])
        #expect(standard.individualApplications.map(\.path) == ["/System/Library/CoreServices/Finder.app"])
    }
}
