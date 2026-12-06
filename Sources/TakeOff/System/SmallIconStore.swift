import AppKit
import Observation
import SwiftUI
import TakeOffCore

/// Small application icons for the settings picker and icon row, each drawn once, off the main thread.
///
/// Why it exists: the first draw of a workspace icon at small size costs about 13 ms on the main thread (measured
/// 2026-12-06), because the image carries up to 32 representations up to 2048 px. Drawing it here, once, into a
/// small bitmap keeps the sheet smooth. It does not use the launcher's `IconCache`, which has a byte limit and a
/// single `onIconReady` consumer.
///
/// There is no eviction: a few hundred 40 px icons are about 6 KB each. Icons and failures are kept until
/// relaunch; an app's icon change is not picked up.
///
/// Producer-Consumer, as in `IconCache`: requests queue and one drain task draws one icon at a time, so the
/// blocking drawing never holds more than one thread of the global pool.
@MainActor
@Observable
final class SmallIconStore {
    /// Side of the drawn bitmap in pixels, twice the point size so icons stay sharp on Retina.
    nonisolated static let pixelLength = 40
    /// Side of the delivered image in points.
    static let pointLength: CGFloat = 20

    private var iconsByIdentity: [ApplicationIdentity: NSImage] = [:]
    /// Last in, first out: the most recently requested is drawn first so visible rows fill first after a scroll.
    @ObservationIgnored private var pendingIdentities: [ApplicationIdentity] = []
    @ObservationIgnored private var drainTask: Task<Void, Never>?
    /// Identities whose icon could not be drawn; readable for tests.
    @ObservationIgnored private(set) var failedIdentities: Set<ApplicationIdentity> = []

    /// The cached small icon, or nil while it is not ready.
    ///
    /// A miss queues the icon (starting the drain if idle) as a side effect, and views that read it redraw when it
    /// arrives, so call it from a view body. A re-request moves a queued icon to the front. An app whose icon
    /// failed to draw stays nil and is not tried again.
    func icon(for application: InstalledApplication) -> NSImage? {
        let identity = application.identity
        if let icon = iconsByIdentity[identity] { return icon }
        guard !failedIdentities.contains(identity) else { return nil }
        pendingIdentities.removeAll { $0 == identity }
        pendingIdentities.append(identity)
        startDrainingIfIdle()
        return nil
    }

    private func startDrainingIfIdle() {
        guard drainTask == nil else { return }
        drainTask = Task { [weak self] in
            await self?.drain()
        }
    }

    private func drain() async {
        while let identity = pendingIdentities.popLast() {
            // A view body may re-request an icon while it is being drawn, which queues it again.
            guard iconsByIdentity[identity] == nil, !failedIdentities.contains(identity) else { continue }
            let image = await Self.drawIcon(atPath: identity.path)
            if let image {
                iconsByIdentity[identity] = NSImage(
                    cgImage: image, size: NSSize(width: Self.pointLength, height: Self.pointLength))
            } else {
                failedIdentities.insert(identity)
            }
        }
        drainTask = nil
    }

    /// Draws the workspace icon into a bitmap; nil when the app is gone (the workspace would answer with a generic
    /// icon) or the bitmap cannot be made. Same technique as `IconDecoder.decodeSystemIcon`.
    @concurrent
    private static func drawIcon(atPath path: String) async -> CGImage? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Self.pixelLength, pixelsHigh: Self.pixelLength, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 32),
            let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: Self.pixelLength, height: Self.pixelLength))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.cgImage
    }
}

/// A small icon, or a rounded placeholder of the same size while it loads so rows never shift.
struct SmallIconView: View {
    /// The icon, nil while it loads.
    let icon: NSImage?
    /// Side in points.
    let size: CGFloat

    /// The icon or the placeholder.
    var body: some View {
        if let icon {
            Image(nsImage: icon).resizable().frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.22)
                .fill(Color.takeOffRaisedSurface)
                .frame(width: size, height: size)
        }
    }
}
