import Foundation

/// App-wide names, paths, file names and keys.
enum AppConstants {
    /// The short name, used in alerts, tooltips and folder names.
    static let productName = "TakeOff"
    /// The full product name.
    static let productLine = "TakeOff Launcher"
    /// Shown in place of a version number when there's no app bundle (`swift run`).
    static let developmentVersion = "dev"

    /// Holds the history and lock files.
    static let dataFolder = URL.applicationSupportDirectory.appending(path: productName, directoryHint: .isDirectory)
    /// `dataFolder` as written in messages.
    static let dataFolderDisplayPath = "~/Library/Application Support/\(productName)"

    /// The running bundle's version, or nil under `swift run`.
    static var runningVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: InfoPlistKeys.shortVersion) as? String
    }

    /// Files in `dataFolder`.
    enum Files {
        /// The launch history.
        static let history = "launch-history.json"
        /// Start of the name an unreadable history is renamed to.
        static let setAsideHistoryPrefix = "launch-history.unreadable-"
        /// End of the name an unreadable history is renamed to.
        static let setAsideHistoryExtension = ".json"
        /// The single-instance lock.
        static let lock = "TakeOff.lock"
    }

    /// Info.plist keys TakeOff reads.
    enum InfoPlistKeys {
        /// The version shown to the user.
        static let shortVersion = "CFBundleShortVersionString"
        /// The bundle ID.
        static let bundleIdentifier = "CFBundleIdentifier"
        /// The executable's file name.
        static let executable = "CFBundleExecutable"
        /// True for an app with no windows or Dock icon (a helper); TakeOff doesn't list those.
        static let backgroundOnly = "LSBackgroundOnly"
    }

    /// The layout of an app bundle.
    enum Bundles {
        /// The extension of an app bundle, compared case-insensitively.
        static let applicationExtension = "app"
        /// The Info.plist, relative to the bundle.
        static let infoPlistSubpath = "/Contents/Info.plist"
        /// The executable folder, relative to the bundle.
        static let executableFolderSubpath = "/Contents/MacOS/"
        /// Prefix of the stand-in ID for apps without a bundle ID (ADR 0004).
        static let pathIdentifierPrefix = "path:"
    }

    /// Where apps are looked for.
    enum ApplicationFolders {
        /// Searched folders with absolute paths.
        static let systemRoots = ["/Applications", "/System/Applications"]
        /// The searched folder inside the home folder.
        static let userRootName = "Applications"
        /// Apps outside the searched folders.
        static let individualApplications = ["/System/Library/CoreServices/Finder.app"]
    }

    /// SF Symbol names.
    enum Symbols {
        /// The search field's clear button.
        static let clearSearch = "xmark.circle.fill"
        /// The Settings gear.
        static let settings = "gearshape"
        /// The help button.
        static let help = "info.circle"
        /// The menu bar warning.
        static let warning = "exclamationmark.triangle.fill"
    }
}
