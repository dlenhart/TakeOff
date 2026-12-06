import Foundation

/// The words that tell which version of TakeOff is running.
enum VersionLabel {
    /// "TakeOff Launcher v1.0.0" for a bundle version; "TakeOff Launcher dev" when there is none, as under `swift run`.
    static func text(bundleVersion: String?) -> String {
        guard let bundleVersion, !bundleVersion.isEmpty else { return "TakeOff Launcher dev" }
        return "TakeOff Launcher v\(bundleVersion)"
    }

    /// The text for the running app, from its bundle's short version string.
    static var textForRunningApp: String {
        text(bundleVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }
}
