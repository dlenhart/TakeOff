import AppKit
import SwiftUI

/// The one palette for the launcher, Settings and About, so the three look like one app.
///
/// SwiftUI uses the matching `Color` accessors below.
@MainActor
enum TakeOffColors {
    /// The launcher panel's fill, slightly see-through.
    static let panelBackground = NSColor(srgbRed: 27 / 255, green: 32 / 255, blue: 40 / 255, alpha: 0.96)
    /// The fill of windows, opaque.
    static let windowBackground = NSColor(srgbRed: 27 / 255, green: 32 / 255, blue: 40 / 255, alpha: 1)
    /// Outlines, such as the panel's border.
    static let border = NSColor(srgbRed: 73 / 255, green: 82 / 255, blue: 95 / 255, alpha: 1)
    /// Surfaces lifted off the background: the search pill and Settings boxes.
    static let raisedSurface = NSColor(srgbRed: 44 / 255, green: 52 / 255, blue: 63 / 255, alpha: 1)
    /// Main text.
    static let primaryText = NSColor(srgbRed: 243 / 255, green: 246 / 255, blue: 250 / 255, alpha: 1)
    /// Hints and secondary lines.
    static let mutedText = NSColor(srgbRed: 180 / 255, green: 189 / 255, blue: 201 / 255, alpha: 1)
}

/// The palette for SwiftUI views, wrapping `TakeOffColors` so both toolkits share one set of values.
///
/// Declared on `ShapeStyle` so `.foregroundStyle(.takeOffMutedText)` and `.background(...)` read naturally;
/// `Color.takeOffRaisedSurface` works where a `Color` is required.
@MainActor
extension ShapeStyle where Self == Color {
    /// SwiftUI form of `TakeOffColors.windowBackground`.
    static var takeOffWindowBackground: Color { Color(nsColor: TakeOffColors.windowBackground) }
    /// SwiftUI form of `TakeOffColors.raisedSurface`.
    static var takeOffRaisedSurface: Color { Color(nsColor: TakeOffColors.raisedSurface) }
    /// SwiftUI form of `TakeOffColors.primaryText`.
    static var takeOffPrimaryText: Color { Color(nsColor: TakeOffColors.primaryText) }
    /// SwiftUI form of `TakeOffColors.mutedText`.
    static var takeOffMutedText: Color { Color(nsColor: TakeOffColors.mutedText) }
}
