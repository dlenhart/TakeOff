import AppKit

/// Where everything in the launcher panel sits, origin top-left. Separate from the view so it can be tested.
enum LauncherLayout {
    /// Panel size in points.
    static let panelSize = NSSize(width: 900, height: 274)
    /// Panel corner radius.
    static let cornerRadius = 28.0
    /// Panel border width.
    static let borderWidth = 1.0
    /// Distance from the top to the centre icon's middle.
    static let iconCenterFromTop = 93.0

    /// The app name, full width so long names truncate.
    static let titleFrame = NSRect(x: 18, y: 165, width: 864, height: 20)
    /// App name font size.
    static let titleFontSize = 16.0
    /// The folder line under the name.
    static let folderFrame = NSRect(x: 18, y: 186, width: 864, height: 14)
    /// Folder line font size.
    static let folderFontSize = 11.0
    /// The search pill, centred below the folder line.
    static let searchPillFrame = NSRect(x: 300, y: 206, width: 300, height: 44)
    /// Search pill corner radius.
    static let searchPillCornerRadius = 22.0
    /// Search text and placeholder font size.
    static let searchFontSize = 15.0
    /// Equal margins either side of the search field inside the pill, leaving room for the clear button.
    static let searchFieldHorizontalInset = 40.0
    /// Clear button size.
    static let clearButtonSize = 20.0
    /// Gap between the clear button and the pill's right end.
    static let clearButtonTrailingInset = 12.0
    /// The clear button, in the pill's coordinates, vertically centred.
    static let clearButtonFrame = NSRect(
        x: searchPillFrame.width - clearButtonTrailingInset - clearButtonSize, y: (searchPillFrame.height - clearButtonSize) / 2,
        width: clearButtonSize, height: clearButtonSize)

    /// Inset of the bottom-row items from the edges.
    static let cornerInset = 14.0
    /// Gear button size.
    static let settingsButtonSize = 20.0
    /// The gear, bottom-left.
    static let settingsButtonFrame = NSRect(
        x: cornerInset, y: panelSize.height - cornerInset - settingsButtonSize, width: settingsButtonSize, height: settingsButtonSize)
    /// Gap between the bottom-row buttons.
    static let bottomRowButtonSpacing = 8.0
    /// The info button, right of the gear.
    static let infoButtonFrame = NSRect(
        x: settingsButtonFrame.maxX + bottomRowButtonSpacing, y: settingsButtonFrame.minY,
        width: settingsButtonSize, height: settingsButtonSize)
    /// Point size of the gear and info symbols.
    static let bottomRowSymbolPointSize = 13.0
    /// Version label font size.
    static let versionFontSize = 11.0
}

/// Sizes and spacing for the SwiftUI windows (Settings, Help, About, app picker).
enum WindowLayout {
    /// Width of the Settings and Help windows.
    static let formWidth = 460.0
    /// Outer padding of the About and Help windows.
    static let contentPadding = 24.0

    /// Width of the About window.
    static let aboutWidth = 300.0
    /// The app icon in the About window.
    static let aboutIconSize = 96.0
    /// Gap between the About lines.
    static let aboutLineSpacing = 8.0

    /// Gap between help groups.
    static let helpGroupSpacing = 16.0
    /// Gap between lines within a help group.
    static let helpLineSpacing = 6.0

    /// The app picker sheet.
    static let appPickerSize = CGSize(width: 400, height: 500)
    /// Padding around the picker's filter field and footer.
    static let appPickerPadding = 12.0
    /// Gap between a row's checkbox, icon and name.
    static let appPickerRowSpacing = 8.0
    /// Icon size in the picker rows.
    static let appPickerIconSize = 20.0
    /// Icon size in the Settings top-apps row.
    static let topAppsIconSize = 24.0
    /// Gap between icons in the top-apps row.
    static let topAppsIconSpacing = 6.0
    /// Placeholder corner radius as a fraction of the icon size.
    static let smallIconCornerRatio = 0.22
}

/// Sizes of the menu bar icon.
enum MenuBarIconLayout {
    /// Points per side of the icon.
    static let pointSide = 18.0
    /// Point size of the warning triangle.
    static let warningPointSize = 9.0
    /// Gap between the icon and the warning triangle.
    static let warningGap = 1.0
}
