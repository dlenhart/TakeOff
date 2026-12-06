import AppKit

/// The menu bar icon, with and without a warning sign. Template images, so they follow light and dark mode.
@MainActor
enum MenuBarIcon {
    /// Points per side.
    static let pointSide = MenuBarIconLayout.pointSide

    /// From the PNG data embedded by Scripts/make-menu-bar-icon.swift.
    static let silhouette = makeSilhouette()

    /// With a warning triangle, for unresolved problems.
    static let silhouetteWithWarning = makeSilhouetteWithWarning()

    private static func makeSilhouette() -> NSImage {
        let image = NSImage(size: NSSize(width: pointSide, height: pointSide))
        for (name, base64) in [("1x", MenuBarIconData.oneXBase64), ("2x", MenuBarIconData.twoXBase64)] {
            // Embedded data, so a failure means a broken build.
            guard let data = Data(base64Encoded: base64), let representation = NSBitmapImageRep(data: data) else {
                preconditionFailure("The embedded \(name) menu bar icon cannot be decoded; run Scripts/make-menu-bar-icon.swift again")
            }
            representation.size = image.size
            image.addRepresentation(representation)
        }
        image.isTemplate = true
        return image
    }

    private static func makeSilhouetteWithWarning() -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: MenuBarIconLayout.warningPointSize, weight: .semibold)
        guard
            let warning = NSImage(systemSymbolName: AppConstants.Symbols.warning, accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else { preconditionFailure("The system symbol \(AppConstants.Symbols.warning) is missing") }
        let gap = MenuBarIconLayout.warningGap
        let size = NSSize(width: pointSide + gap + warning.size.width, height: pointSide)
        // Drawn at the screen's scale; alpha-only, so still a template.
        let image = NSImage(size: size, flipped: false) { _ in
            silhouette.draw(in: NSRect(x: 0, y: 0, width: pointSide, height: pointSide))
            warning.draw(in: NSRect(origin: NSPoint(x: pointSide + gap, y: 0), size: warning.size))
            return true
        }
        image.isTemplate = true
        return image
    }
}
