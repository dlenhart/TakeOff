import Carbon.HIToolbox
import Foundation
import TakeOffCore

/// Every sentence and label the user sees, grouped by where it appears.
enum UserText {
    private static let dataFolder = AppConstants.dataFolderDisplayPath

    /// Alert headings.
    enum Alerts {
        /// The heading of ordinary alerts.
        static let heading = AppConstants.productName
    }

    // MARK: Startup

    /// Shown when TakeOff can't start.
    enum Startup {
        /// Heading when the lock file can't be made.
        static let couldNotStartHeading = "TakeOff could not start"
        /// The lock file couldn't be made.
        static func lockFileFailed(_ reason: String) -> String {
            "TakeOff could not create its lock file in \(dataFolder) (\(reason)). "
                + "It is needed so that two copies never overwrite the history. Check that folder's permissions, then open TakeOff again."
        }
        /// Heading when another copy is running.
        static let alreadyRunningHeading = "TakeOff is already running"
        /// Another copy is running.
        static let alreadyRunning =
            "Use the TakeOff icon in the menu bar, or the shortcut. To restart TakeOff, choose Quit TakeOff from the TakeOff icon's menu first."
    }

    // MARK: Launcher

    /// The launcher panel.
    enum Launcher {
        /// The first scan is still running.
        static let loading = "Loading apps"
        /// The scan found no apps.
        static let noApplications = "No apps found"
        /// Nothing matches the typed text.
        static let noMatches = "No matching apps"
        /// The scan failed with no earlier list.
        static let catalogFailed = "Apps could not be loaded"
        /// The search field's placeholder.
        static let searchPlaceholder = "Type to filter"
        /// Accessibility label of the clear button.
        static let clearSearch = "Clear search"
        /// Tooltip and accessibility label of the gear.
        static let settingsButton = "Settings"
        /// Tooltip and accessibility label of the info button.
        static let helpButton = "How to use TakeOff"

        /// "TakeOff v1.0.0", or "TakeOff dev" without a bundle version.
        static func versionLabel(bundleVersion: String?) -> String {
            guard let bundleVersion, !bundleVersion.isEmpty else { return "\(AppConstants.productName) \(AppConstants.developmentVersion)" }
            return "\(AppConstants.productName) v\(bundleVersion)"
        }
        /// The version label for the running app.
        static var versionLabelForRunningApp: String { versionLabel(bundleVersion: AppConstants.runningVersion) }

        /// No screen to show the panel on.
        static let noDisplay = "TakeOff found no display to appear on. Connect a display and try again."
        /// The search field wouldn't take focus.
        static let searchFieldRefusedTyping = "TakeOff's search field could not take typing. Reopen TakeOff."
        /// A scroll value couldn't be used.
        static func unusableMovement(_ error: any Error) -> String {
            "TakeOff received a movement it could not use (\(error)). Close the panel and try again."
        }
        /// The outside-click monitor couldn't start.
        static let outsideClickWatchFailed =
            "TakeOff could not watch for clicks outside its panel. Press Esc to close the panel, and reopen TakeOff."
    }

    // MARK: Launching

    /// Opening an app.
    enum Launch {
        /// The app has moved or been deleted.
        static func applicationMissing(_ name: String) -> String {
            "“\(name)” is no longer where TakeOff found it. The app list is being rescanned; try again in a moment."
        }
        /// macOS refused to open the app.
        static func launchRejected(_ name: String, reason: String) -> String {
            "macOS did not open “\(name)”. \(reason) Try opening it from Finder."
        }
        /// Anything else went wrong.
        static func unexpected(_ name: String, error: any Error) -> String {
            "Something unexpected happened while opening “\(name)” (\(error)). Try again."
        }
    }

    // MARK: App list

    /// Scanning the app folders.
    enum Catalog {
        /// No app folder could be read.
        static let noFolderReadable = "No application folder could be read."
        /// A scan failed.
        static func scanFailed(reason: String) -> String { "Scanning for applications failed. \(reason)" }
        /// Some folders couldn't be read.
        static func skippedFolders(_ paths: [String]) -> String {
            "These folders could not be read, so some apps may be missing: \(paths.joined(separator: ", "))"
        }
        /// Some apps couldn't be used.
        static func malformedBundles(_ paths: [String]) -> String { "These apps could not be used: \(paths.joined(separator: ", "))" }
        /// Folder watching couldn't start.
        static func folderWatchFailed(_ error: any Error) -> String {
            "TakeOff cannot watch the application folders (\(error)), so apps installed or removed from now on "
                + "appear only after Rescan Applications in this menu. Reopen TakeOff to try again."
        }
    }

    // MARK: History

    /// Launch history problems.
    enum History {
        /// The history file is a link.
        static func historyIsLink(_ fileName: String) -> String { "\(fileName) is a symbolic link; TakeOff does not replace links." }
        /// A day can't be written in the file format.
        static func dayOutOfRange(_ error: any Error) -> String {
            "A launch day is outside the supported years 0001 to 9999 (\(error))."
        }

        /// The message for a load or save error.
        static func problem(for error: any Error) -> String {
            guard let historyError = error as? HistoryError else {
                return "TakeOff could not read its launch history (\(error)). It was left untouched and launches will not be saved. "
                    + "Check the folder \(dataFolder), then reopen TakeOff."
            }
            switch historyError {
            case .unreadable(let movedTo?):
                return "TakeOff could not read its launch history, so ordering starts over. "
                    + "The old file was kept at \(movedTo). New launches are saved; keep or delete the old file."
            case .unreadable(nil):
                return "TakeOff could not read its launch history. It was left untouched and launches will not be saved. "
                    + "Check the permissions of the folder \(dataFolder) and that its files are not links, then reopen TakeOff."
            case .fromNewerVersion(let version):
                return "The launch history was written by a newer version of TakeOff (format \(version)). "
                    + "It was left untouched and launches will not be saved. Open the newer version of TakeOff instead."
            case .unwritable(let reason):
                return "TakeOff could not save its launch history. \(reason) Counts are kept until TakeOff quits. "
                    + "Check the free disk space and the permissions of the folder \(dataFolder)."
            }
        }
    }

    // MARK: Shortcut

    /// Shortcut problems.
    @MainActor
    enum ShortcutProblem {
        private static let whereSettingsAre = "Choose a shortcut in Settings: right-click the TakeOff icon in the menu bar."

        /// Why it failed, phrased to follow "because".
        static func reason(for error: any Error) -> String {
            switch error as? ShortcutError {
            case .missingModifier:
                return "a shortcut needs Command, Control, or Option"
            case .unavailable(let status) where status == eventHotKeyExistsErr:
                return "another app or macOS already uses it"
            case .unavailable(let status):
                return "macOS refused it (error \(status))"
            case nil:
                return "of an unexpected error (\(error))"
            }
        }

        /// The shortcut couldn't be registered at startup.
        static func activationFailed(_ shortcut: Shortcut, error: any Error) -> String {
            "TakeOff could not set up its shortcut \(ShortcutText.text(for: shortcut)), because \(reason(for: error)). "
                + "The menu bar T still opens TakeOff. \(whereSettingsAre)"
        }

        /// The saved shortcut couldn't be read.
        static func storedShortcutUnreadable(using shortcut: Shortcut) -> String {
            "TakeOff could not read the shortcut saved in its preferences, so it is using \(ShortcutText.text(for: shortcut)) for now. "
                + "The saved value was left as it was. \(whereSettingsAre)"
        }
    }

    // MARK: Menu bar

    /// The menu bar icon and its menu.
    enum MenuBar {
        /// Tooltip and accessibility label with no problems.
        static let tooltip = AppConstants.productName
        /// Accessibility label with problems.
        static func problemSummary(count: Int) -> String {
            count == 1 ? "TakeOff has a problem" : "TakeOff has \(count) problems"
        }
        /// Tooltip with problems.
        static func problemTooltip(count: Int) -> String { "\(problemSummary(count: count)). Right-click for details." }
        /// The click monitor couldn't start.
        static let clickWatchFailed =
            "TakeOff could not watch clicks on its menu bar item, so a click while the launcher is open may reopen it. "
            + "Use the shortcut or Esc to close the launcher, and reopen TakeOff."

        /// Menu section above the problems.
        static let problemsHeader = "Problems"
        /// Menu item.
        static let help = "How to Use TakeOff"
        /// Menu item.
        static let about = "About TakeOff"
        /// Menu item.
        static let settings = "Settings…"
        /// Menu item.
        static let rescan = "Rescan Applications"
        /// Menu item.
        static let quit = "Quit TakeOff"
    }

    // MARK: Windows

    /// Window titles and the no-display problem.
    enum Windows {
        /// The About window's title.
        static let aboutTitle = "About TakeOff"
        /// The Settings window's title.
        static let settingsTitle = "TakeOff Settings"
        /// The help window's title.
        static let helpTitle = "How to Use TakeOff"
        /// No screen to show a window on.
        static func noDisplay(for windowTitle: String) -> String {
            "TakeOff found no display to show \(windowTitle) on. Connect a display and try again."
        }
    }

    // MARK: Settings

    /// The Settings form.
    enum SettingsForm {
        /// Section heading.
        static let shortcutSection = "Shortcut"
        /// Row label.
        static let openTakeOff = "Open TakeOff"
        /// Button text while recording.
        static let recordingPrompt = "Type the new shortcut…"
        /// Hint while recording.
        static let recordingHint = "Hold Command, Control, or Option and press a key. Esc cancels."
        /// Hint while not recording.
        static let recordHint = "Click the shortcut to record a new one."
        /// The spelled-out shortcut in brackets.
        static func spelledOutShortcut(_ text: String) -> String { "(\(text))" }
        /// The registered shortcut isn't working.
        static func shortcutNotWorking(_ shortcutText: String) -> String { "\(shortcutText) is not working. Record another shortcut." }
        /// A recorded shortcut was refused.
        static func shortcutRefused(reason: String, keptShortcutText: String?) -> String {
            let kept = keptShortcutText.map { "TakeOff still uses \($0)." } ?? "No shortcut is working."
            return "That shortcut cannot be used, because \(reason). \(kept)"
        }

        /// Section heading.
        static let startupSection = "Startup"
        /// Toggle label.
        static let launchAtLogin = "Launch at login"
        /// Launch at login couldn't be changed.
        static func launchAtLoginFailed(_ error: any Error, isRunningFromAppBundle: Bool) -> String {
            let hint = isRunningFromAppBundle
                ? "Check System Settings > General > Login Items."
                : "Launch at login works only for TakeOff.app, not under swift run."
            return "TakeOff could not change launch at login: \(error.localizedDescription) \(hint)"
        }
        /// Launch at login waits for approval.
        static let launchAtLoginAwaitingApproval =
            "macOS waits for your approval: allow TakeOff in System Settings > General > Login Items."

        /// The saved top apps couldn't be read.
        static let topAppsUnreadable =
            "TakeOff could not read your chosen top apps, so it orders apps by use. Choose them again in Settings."
    }

    // MARK: Top apps

    /// The top apps section and its picker.
    enum TopApps {
        /// Section heading.
        static let section = "Top apps"
        /// Toggle label.
        static let toggle = "User sets top used apps (max \(ChosenTopApps.limit))"
        /// Row label.
        static let chooseLabel = "Choose up to ten apps" // "ten" matches ChosenTopApps.limit
        /// Opens the picker.
        static let selectButton = "Select apps…"
        /// No picks yet.
        static let noneChosen = "No apps chosen yet."
        /// e.g. "3 of 10".
        static func chosenCount(_ count: Int) -> String { "\(count) of \(ChosenTopApps.limit)" }
        /// The scan is still running.
        static let stillScanning = "TakeOff is still scanning your apps."
        /// The scan failed.
        static let scanFailed = "TakeOff could not read your apps. Try Rescan Applications in the menu."
        /// The picker's filter placeholder.
        static let filterPlaceholder = "Filter"
        /// Closes the picker.
        static let done = "Done"
    }

    // MARK: Help

    /// The help window.
    enum Help {
        /// A heading and its lines.
        struct Group: Equatable {
            /// The heading.
            let heading: String
            /// One paragraph per line.
            let lines: [String]
        }

        /// A help line split into its bold label (if any) and the rest.
        struct LabeledLine: Equatable {
            /// e.g. "Open: ", or nil when the line has no label.
            let label: String?
            let text: String
        }

        /// Closes the window.
        static let okButton = "OK"
        /// Closes the window and opens About.
        static let aboutButton = "About TakeOff"

        /// Splits a leading label like "Open:" from the rest, for bold display. Only a colon near the start counts.
        static func labelAndText(of line: String) -> LabeledLine {
            let longestLabelLength = 20
            guard let colonRange = line.range(of: ": "),
                  line.distance(from: line.startIndex, to: colonRange.lowerBound) < longestLabelLength
            else { return LabeledLine(label: nil, text: line) }
            return LabeledLine(label: String(line[..<colonRange.upperBound]), text: String(line[colonRange.upperBound...]))
        }

        /// The "Open:" line with the current shortcut.
        static func openLine(shortcutText: String, spelledOutShortcutText: String) -> String {
            "Open: press \(shortcutText) (\(spelledOutShortcutText)), or click the TakeOff icon in the menu bar."
        }

        /// All groups, with the current shortcut.
        static func groups(shortcutText: String, spelledOutShortcutText: String) -> [Group] {
            [
                Group(heading: "How to use TakeOff", lines: [
                    openLine(shortcutText: shortcutText, spelledOutShortcutText: spelledOutShortcutText),
                    "Find an app: start typing. Names that start with what you type come first.",
                    "Move: Tab or → for the next app, Shift+Tab or ← for the previous one. You can also scroll or swipe.",
                    "Open apps: press Return, or click an app's icon.",
                    "Close: Esc clears your typing; Esc again closes TakeOff. Clicking anywhere else closes it too.",
                    "In the middle: your most-used apps, or your own top apps if you turned that on in Settings.",
                ]),
                Group(heading: "More options", lines: [
                    "Right-click (or Control-click) the TakeOff icon in the menu bar for Settings, About, Rescan Applications and Quit.",
                    "If the menu bar icon shows a warning sign, that menu explains what is wrong.",
                    "Settings (the gear in the launcher, or the menu) changes the shortcut, starts TakeOff at login, and chooses your top apps.",
                ]),
                Group(heading: "Good to know", lines: [
                    "TakeOff lists the apps in Applications, in the Applications folder in your home folder, and the system apps, "
                        + "leaving out uninstallers and background helpers. New apps appear on their own; if one does not, choose Rescan Applications.",
                    "TakeOff needs no special permissions. What you open is remembered only on this Mac.",
                ]),
            ]
        }
    }

    // MARK: About

    /// The About window.
    enum About {
        /// Product name.
        static let productLine = AppConstants.productLine
        /// Copyright line.
        static let copyrightLine = "© 2026 Drew D. Lenhart"
        /// Company line.
        static let companyLine = "dd/l software"

        /// "Version 1.0.0", or "Version dev" without a bundle version.
        static func versionLine(bundleVersion: String?) -> String {
            guard let bundleVersion, !bundleVersion.isEmpty else { return "Version \(AppConstants.developmentVersion)" }
            return "Version \(bundleVersion)"
        }
        /// The version line for the running app.
        static var versionLineForRunningApp: String { versionLine(bundleVersion: AppConstants.runningVersion) }
    }
}
