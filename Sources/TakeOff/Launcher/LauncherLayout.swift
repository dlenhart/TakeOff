import AppKit

/// Where everything in the launcher panel sits, in the panel's flipped coordinates (origin top-left).
///
/// Kept apart from the view so the spacing between the parts can be tested without building any UI.
enum LauncherLayout {
    /// The size of the panel in points.
    static let panelSize = NSSize(width: 900, height: 274)
    /// The rounding of the panel's corners.
    static let cornerRadius = 28.0
    /// The thickness of the outline around the panel.
    static let borderWidth = 1.0
    /// How far below the panel's top the centered icon's middle sits.
    static let iconCenterFromTop = 93.0

    /// The selected name, spanning the panel so a long name truncates instead of shrinking the frame.
    static let titleFrame = NSRect(x: 18, y: 165, width: 864, height: 20)
    /// The size of the selected name's text.
    static let titleFontSize = 16.0
    /// The folder line under the name.
    static let folderFrame = NSRect(x: 18, y: 186, width: 864, height: 14)
    /// The size of the folder line's text.
    static let folderFontSize = 11.0
    /// The search pill, centered below the folder line.
    static let searchPillFrame = NSRect(x: 300, y: 206, width: 300, height: 44)

    /// The distance of the bottom-row items from the panel's edges.
    static let cornerInset = 14.0
    /// The width and height of the settings button.
    static let settingsButtonSize = 20.0
    /// The settings button, bottom-left, opposite the version label.
    static let settingsButtonFrame = NSRect(
        x: cornerInset, y: panelSize.height - cornerInset - settingsButtonSize, width: settingsButtonSize, height: settingsButtonSize)
    /// The gap between the bottom-row buttons.
    static let bottomRowButtonSpacing = 8.0
    /// The info button, right of the gear, same size and height.
    static let infoButtonFrame = NSRect(
        x: settingsButtonFrame.maxX + bottomRowButtonSpacing, y: settingsButtonFrame.minY,
        width: settingsButtonSize, height: settingsButtonSize)
}
