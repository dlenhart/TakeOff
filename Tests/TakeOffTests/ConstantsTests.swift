import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

/// Values that must never change by accident: existing users' files and settings depend on them.
struct AppConstantsTests {
    @Test func dataFilesKeepTheirNames() {
        #expect(AppConstants.Files.history == "launch-history.json")
        #expect(AppConstants.Files.lock == "TakeOff.lock")
        #expect(AppConstants.dataFolder.lastPathComponent == "TakeOff")
    }

    @Test func displayPathMatchesTheDataFolder() {
        #expect(AppConstants.dataFolderDisplayPath == "~/Library/Application Support/TakeOff")
        #expect(AppConstants.dataFolder.path(percentEncoded: false).hasSuffix("/Library/Application Support/TakeOff/"))
    }

    @Test func pathIdentifierPrefixIsUnchanged() {
        // Stored in launch history for apps without a bundle ID (ADR 0004).
        #expect(AppConstants.Bundles.pathIdentifierPrefix == "path:")
    }
}

struct UserTextTests {
    @Test func versionLabelFallsBackToDev() {
        #expect(UserText.Launcher.versionLabel(bundleVersion: nil) == "TakeOff Launcher dev")
        #expect(UserText.Launcher.versionLabel(bundleVersion: "") == "TakeOff Launcher dev")
    }

    @Test func folderProblemsListThePaths() {
        #expect(UserText.Catalog.skippedFolders(["/a", "/b"])
            == "These folders could not be read, so some apps may be missing: /a, /b")
        #expect(UserText.Catalog.malformedBundles(["/x.app"]) == "These apps could not be used: /x.app")
    }

    @Test func menuBarProblemTextCountsProblems() {
        #expect(UserText.MenuBar.problemSummary(count: 1) == "TakeOff has a problem")
        #expect(UserText.MenuBar.problemTooltip(count: 3) == "TakeOff has 3 problems. Right-click for details.")
    }

    @Test func topAppsTextUsesTheLimit() {
        #expect(UserText.TopApps.toggle == "User sets top used apps (max \(ChosenTopApps.limit))")
        #expect(UserText.TopApps.chosenCount(3) == "3 of \(ChosenTopApps.limit)")
    }

    @MainActor
    @Test func refusedShortcutSaysWhatIsStillWorking() {
        #expect(UserText.SettingsForm.shortcutRefused(reason: "r", keptShortcutText: "⇧⌘Space")
            == "That shortcut cannot be used, because r. TakeOff still uses ⇧⌘Space.")
        #expect(UserText.SettingsForm.shortcutRefused(reason: "r", keptShortcutText: nil)
            == "That shortcut cannot be used, because r. No shortcut is working.")
    }
}
