import AppKit
import Observation
import SwiftUI
import TakeOffCore

/// Small icons for the Settings picker, drawn once each off the main thread.
///
/// Drawing a workspace icon small on the main thread takes ~13 ms, which made the picker stutter. Kept separate from
/// `IconCache` (byte limit, single listener). No eviction: a few hundred 6 KB icons, kept until relaunch.
/// Producer-Consumer: one task draws one icon at a time.
@MainActor
@Observable
final class SmallIconStore {
    /// Pixels per side (2x for Retina).
    nonisolated static let pixelLength = 40
    /// Points per side.
    static let pointLength: CGFloat = 20

    private var iconsByIdentity: [ApplicationIdentity: NSImage] = [:]
    /// Last in, first out, so visible rows fill first after a scroll.
    @ObservationIgnored private var pendingIdentities: [ApplicationIdentity] = []
    @ObservationIgnored private var drainTask: Task<Void, Never>?
    /// Icons that failed to draw. Readable for tests.
    @ObservationIgnored private(set) var failedIdentities: Set<ApplicationIdentity> = []

    /// The icon, or nil while it loads. A miss queues it, and views reading it redraw when it arrives, so call this
    /// from a view body. Failed icons stay nil.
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
            // A view may have re-queued it while it was drawing.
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

    /// Nil if the app is gone (NSWorkspace would return a generic icon) or the bitmap fails.
    @concurrent
    private static func drawIcon(atPath path: String) async -> CGImage? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return try? WorkspaceIconRenderer.render(path: path, pixelLength: Self.pixelLength)
    }
}
