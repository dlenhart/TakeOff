import AppKit

/// Window positioning.
enum WindowPlacement {
    /// The frame of the screen under the pointer, or the nearest one; nil with no screens.
    @MainActor
    static func pointerScreenFrame() -> CGRect? {
        let frames = NSScreen.screens.map(\.frame)
        return ScreenSelection.index(of: NSEvent.mouseLocation, inFrames: frames).map { frames[$0] }
    }

    /// The origin that centres `size` on `screenFrame`, rounded to whole points.
    static func centeredOrigin(of size: CGSize, in screenFrame: CGRect) -> CGPoint {
        CGPoint(x: (screenFrame.midX - size.width / 2).rounded(), y: (screenFrame.midY - size.height / 2).rounded())
    }
}
