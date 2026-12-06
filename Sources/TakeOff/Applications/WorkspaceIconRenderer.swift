import AppKit

/// Thrown when the system gives no usable picture.
enum IconDecodingError: Error, Equatable {
    case imageUnavailable
    case contextUnavailable
}

/// Draws an app's workspace icon into a square bitmap. Safe off the main actor.
enum WorkspaceIconRenderer {
    private static let bitsPerSample = 8
    private static let samplesPerPixel = 4
    private static let bitsPerPixel = bitsPerSample * samplesPerPixel

    /// The icon for the bundle at `path`, `pixelLength` pixels per side.
    static func render(path: String, pixelLength: Int) throws -> CGImage {
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixelLength, pixelsHigh: pixelLength, bitsPerSample: bitsPerSample,
                samplesPerPixel: samplesPerPixel, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: bitsPerPixel),
            let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap)
        else { throw IconDecodingError.contextUnavailable }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: pixelLength, height: pixelLength))
        NSGraphicsContext.restoreGraphicsState()

        guard let image = bitmap.cgImage else { throw IconDecodingError.imageUnavailable }
        return image
    }
}
