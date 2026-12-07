import Foundation

/// Which scanned apps TakeOff leaves out: uninstallers, and background-only helpers that have no window to show.
enum HiddenApplicationRule {
    private static let uninstallerNameFragment = "uninstall"

    /// Whether the app named `name`, with Info.plist `information`, is left out of the list and search.
    static func isHidden(name: String, information: [String: Any]) -> Bool {
        name.localizedCaseInsensitiveContains(uninstallerNameFragment) || isBackgroundOnly(information)
    }

    // Normally a Boolean, but some bundles store it as a string such as "1" or "YES".
    private static func isBackgroundOnly(_ information: [String: Any]) -> Bool {
        switch information[AppConstants.InfoPlistKeys.backgroundOnly] {
        case let flag as Bool: flag
        case let text as String: (text as NSString).boolValue
        default: false
        }
    }
}
