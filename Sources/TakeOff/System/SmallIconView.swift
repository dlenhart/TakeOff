import AppKit
import SwiftUI

/// An icon, or a same-size placeholder while it loads so rows don't shift.
struct SmallIconView: View {
    /// Nil while loading.
    let icon: NSImage?
    /// Points per side.
    let size: CGFloat

    /// The icon or placeholder.
    var body: some View {
        if let icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * WindowLayout.smallIconCornerRatio)
                .fill(Color.takeOffRaisedSurface)
                .frame(width: size, height: size)
        }
    }
}
