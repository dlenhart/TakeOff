import Foundation

/// Chooses the screen that holds the pointer.
enum ScreenSelection {
    /// The index of the frame holding `point`, or of the nearest one; nil only when there are no frames.
    ///
    /// With the origin at the bottom, the pointer's row is the top edge of its pixel: the top row of a screen
    /// reads as `maxY`, and `minY` already belongs to the screen below.
    static func index(of point: CGPoint, inFrames frames: [CGRect]) -> Int? {
        let containing = frames.firstIndex { frame in
            point.x >= frame.minX && point.x < frame.maxX && point.y > frame.minY && point.y <= frame.maxY
        }
        return containing ?? frames.indices.min { distance(from: point, to: frames[$0]) < distance(from: point, to: frames[$1]) }
    }

    private static func distance(from point: CGPoint, to frame: CGRect) -> Double {
        let nearestX = min(max(point.x, frame.minX), frame.maxX)
        let nearestY = min(max(point.y, frame.minY), frame.maxY)
        return hypot(point.x - nearestX, point.y - nearestY)
    }
}
