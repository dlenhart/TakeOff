import Foundation

/// Picks the screen under the pointer.
enum ScreenSelection {
    /// The frame holding `point`, or the nearest; nil only with no frames.
    /// The pointer on a screen's top row reads as `maxY`, so that edge is included and `minY` isn't.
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
