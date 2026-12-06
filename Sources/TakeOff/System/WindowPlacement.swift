import Foundation

/// Where a window goes on a screen.
enum WindowPlacement {
    /// The origin that puts a window of `size` at the exact centre of `screenFrame`, in whole points so it draws sharply.
    static func centeredOrigin(of size: CGSize, in screenFrame: CGRect) -> CGPoint {
        CGPoint(x: (screenFrame.midX - size.width / 2).rounded(), y: (screenFrame.midY - size.height / 2).rounded())
    }
}
