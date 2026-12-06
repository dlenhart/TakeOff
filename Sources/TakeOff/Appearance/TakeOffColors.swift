import AppKit
import SwiftUI

/// The app's colour palette, shared by AppKit and SwiftUI views.
@MainActor
enum TakeOffColors {
    /// Window fill.
    static let windowBackground = NSColor(srgbRed: 27 / 255, green: 32 / 255, blue: 40 / 255, alpha: 1)
    /// Launcher panel fill: the window fill, slightly translucent.
    static let panelBackground = windowBackground.withAlphaComponent(0.96)
    /// Borders.
    static let border = NSColor(srgbRed: 73 / 255, green: 82 / 255, blue: 95 / 255, alpha: 1)
    /// Raised surfaces: search pill, Settings rows.
    static let raisedSurface = NSColor(srgbRed: 44 / 255, green: 52 / 255, blue: 63 / 255, alpha: 1)
    /// Main text.
    static let primaryText = NSColor(srgbRed: 243 / 255, green: 246 / 255, blue: 250 / 255, alpha: 1)
    /// Secondary text.
    static let mutedText = NSColor(srgbRed: 180 / 255, green: 189 / 255, blue: 201 / 255, alpha: 1)
    /// The highlight behind the hovered carousel icon.
    static let hoverPlate = NSColor(white: 1, alpha: 0.12)
}

/// SwiftUI versions of `TakeOffColors`, so `.foregroundStyle(.takeOffMutedText)` works.
@MainActor
extension ShapeStyle where Self == Color {
    /// `TakeOffColors.windowBackground`.
    static var takeOffWindowBackground: Color { Color(nsColor: TakeOffColors.windowBackground) }
    /// `TakeOffColors.raisedSurface`.
    static var takeOffRaisedSurface: Color { Color(nsColor: TakeOffColors.raisedSurface) }
    /// `TakeOffColors.primaryText`.
    static var takeOffPrimaryText: Color { Color(nsColor: TakeOffColors.primaryText) }
    /// `TakeOffColors.mutedText`.
    static var takeOffMutedText: Color { Color(nsColor: TakeOffColors.mutedText) }
}
