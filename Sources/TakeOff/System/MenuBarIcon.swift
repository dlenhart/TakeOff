import AppKit

/// The arrow-T silhouette shown in the menu bar, and its variant with a warning sign.
///
/// Both are template images, so macOS draws them in the menu bar's own color, light or dark.
@MainActor
enum MenuBarIcon {
    /// The side of the silhouette in points.
    static let pointSide = 18.0

    /// The silhouette, from the PNG data embedded by Scripts/make-menu-bar-icon.swift.
    static let silhouette = makeSilhouette()

    /// The silhouette followed by a small warning triangle, for when a problem is unresolved.
    static let silhouetteWithWarning = makeSilhouetteWithWarning()

    private static func makeSilhouette() -> NSImage {
        let image = NSImage(size: NSSize(width: pointSide, height: pointSide))
        for (name, base64) in [("1x", MenuBarIconData.oneXBase64), ("2x", MenuBarIconData.twoXBase64)] {
            // The data is part of the executable; failing to decode it means a broken build, not a user problem.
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
        let configuration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        guard
            let warning = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration)
        else { preconditionFailure("The system symbol exclamationmark.triangle.fill is missing") }
        let gap = 1.0
        let size = NSSize(width: pointSide + gap + warning.size.width, height: pointSide)
        // Drawn on demand by AppKit at the screen's scale; both parts use only alpha, so the result is a template too.
        let image = NSImage(size: size, flipped: false) { _ in
            silhouette.draw(in: NSRect(x: 0, y: 0, width: pointSide, height: pointSide))
            warning.draw(in: NSRect(origin: NSPoint(x: pointSide + gap, y: 0), size: warning.size))
            return true
        }
        image.isTemplate = true
        return image
    }
}
