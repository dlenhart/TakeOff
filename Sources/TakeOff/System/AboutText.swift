import Foundation

/// The words shown in the About window.
enum AboutText {
    /// The product name.
    static let productLine = "TakeOff Launcher"
    /// The copyright and author line.
    static let copyrightLine = "© 2026 Drew D. Lenhart"
    /// The company line.
    static let companyLine = "dd/l software"

    /// "Version 1.0.0" for a bundle version; "Version dev" when there is none, as under `swift run`.
    static func versionLine(bundleVersion: String?) -> String {
        guard let bundleVersion, !bundleVersion.isEmpty else { return "Version dev" }
        return "Version \(bundleVersion)"
    }

    /// The line for the running app, from its bundle's short version string.
    static var versionLineForRunningApp: String {
        versionLine(bundleVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }
}
