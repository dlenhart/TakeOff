import CoreGraphics
import Foundation

/// Modification dates an icon was drawn from; a new stamp means the icon is stale.
struct IconStamp: Hashable, Sendable {
    let bundleModificationDate: Date?
    let infoPropertyListModificationDate: Date?
}

/// Reads icons from disk. Runs off the main actor, so it must not touch UI state.
struct IconDecoder: Sendable {
    /// The bundle's stamp; throws if it's gone.
    var readStamp: @Sendable (String) throws -> IconStamp
    /// Draws the bundle's icon.
    var decode: @Sendable (String) throws -> CGImage

    /// The real one: dates from disk, icon from NSWorkspace.
    static let system = IconDecoder(readStamp: readSystemStamp, decode: decodeSystemIcon)

    /// Follows links, so a link is stamped by its app. A missing bundle throws; a missing Info.plist just has no date.
    private static func readSystemStamp(path: String) throws -> IconStamp {
        guard let bundleDate = try modificationDate(atPath: path) else { throw CocoaError(.fileReadNoSuchFile) }
        return IconStamp(
            bundleModificationDate: bundleDate,
            infoPropertyListModificationDate: try modificationDate(atPath: path + AppConstants.Bundles.infoPlistSubpath))
    }

    private static let nanosecondsPerSecond = 1_000_000_000.0

    /// Nil when nothing is there; other failures throw.
    private static func modificationDate(atPath path: String) throws -> Date? {
        guard let information = try FileStatus.information(atPath: path) else { return nil }
        let time = information.st_mtimespec
        return Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / nanosecondsPerSecond)
    }

    private static func decodeSystemIcon(path: String) throws -> CGImage {
        try WorkspaceIconRenderer.render(path: path, pixelLength: IconCache.decodedPixelLength)
    }
}
