import AppKit
import TakeOffCore

/// Draws the icons of one session as layers, and turns a click on an icon into a request to open it.
@MainActor
final class CarouselView: NSView {
    /// Called with the application whose icon was clicked.
    var onOpen: ((InstalledApplication) -> Void)?

    private static let animationSeconds = 0.150
    private static let hoverFadeSeconds = 0.100

    private let icons: IconCache
    private let iconCenter: CGPoint
    private var layersByIdentity: [ApplicationIdentity: CALayer] = [:]
    private var slots: [CarouselSlot] = []
    private var applications: [InstalledApplication] = []
    private var pressedApplication: InstalledApplication?
    /// The highlight behind the icon under the pointer; fully transparent when there is none.
    let hoverPlateLayer = CALayer()
    private var hoverTrackingArea: NSTrackingArea?

    /// Creates a view whose centered icon has its middle at `iconCenter`, measured from the bottom left.
    init(frame: NSRect, iconCenter: CGPoint, icons: IconCache) {
        self.icons = icons
        self.iconCenter = iconCenter
        super.init(frame: frame)
        wantsLayer = true
        // First, so every icon is drawn over it.
        hoverPlateLayer.backgroundColor = NSColor(white: 1, alpha: 0.12).cgColor
        hoverPlateLayer.opacity = 0
        layer?.addSublayer(hoverPlateLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("CarouselView is created in code") }

    /// The identities whose icons are drawn now.
    var drawnIdentities: Set<ApplicationIdentity> { Set(layersByIdentity.keys) }

    /// Draws `session`. Items that stay move there, over 150 ms when `isAnimated`.
    func show(_ session: LauncherSession, isAnimated: Bool) {
        applications = session.layout.applications
        slots = CarouselGeometry.drawnSlots(
            position: session.motion.position, itemCount: applications.count, isLooping: session.layout.isLooping)

        withoutImplicitAnimation {
            removeLayers(except: Set(slots.map { applications[$0.index].identity }))
            for slot in slots { draw(slot, isAnimated: isAnimated) }
        }
        // Icons move under a pointer that does not; the plate returns with the next real mouse move.
        hideHoverPlate(isAnimated: false)
        startTrackingMouseMoves()
    }

    /// Removes every icon, so nothing is drawn or redrawn while there is nothing to show.
    func clear() {
        applications = []
        slots = []
        pressedApplication = nil
        withoutImplicitAnimation { removeLayers(except: []) }
        hideHoverPlate(isAnimated: false)
        stopTrackingMouseMoves()
    }

    /// Replaces the picture of one icon, if it is drawn.
    func redrawIcon(for identity: ApplicationIdentity) {
        guard let iconLayer = layersByIdentity[identity] else { return }
        withoutImplicitAnimation { iconLayer.contents = icons.icon(for: identity) }
    }

    // MARK: Layers

    private func draw(_ slot: CarouselSlot, isAnimated: Bool) {
        let identity = applications[slot.index].identity
        let existingLayer = layersByIdentity[identity]
        let iconLayer = existingLayer ?? makeLayer(for: identity)
        let visibleLayer = existingLayer?.presentation() ?? iconLayer
        var startTransform = visibleLayer.transform
        var startOpacity = visibleLayer.opacity
        if existingLayer == nil {
            // An item that comes into view slides in from the edge, as in the prototype.
            let edgePlace = CarouselGeometry.place(offset: slot.offset < 0 ? -CarouselGeometry.hiddenDistance : CarouselGeometry.hiddenDistance)
            startTransform = Self.transform(horizontalOffset: edgePlace.horizontalOffset, size: edgePlace.size)
            startOpacity = Float(edgePlace.opacity)
        }

        let place = CarouselGeometry.place(offset: slot.offset)
        iconLayer.removeAllAnimations()
        iconLayer.transform = Self.transform(horizontalOffset: place.horizontalOffset, size: place.size)
        iconLayer.opacity = Float(place.opacity)
        guard isAnimated else { return }
        animate("transform", of: iconLayer, from: startTransform)
        animate("opacity", of: iconLayer, from: startOpacity)
    }

    private func makeLayer(for identity: ApplicationIdentity) -> CALayer {
        let iconLayer = CALayer()
        iconLayer.bounds = CGRect(x: 0, y: 0, width: CarouselGeometry.centeredIconSize, height: CarouselGeometry.centeredIconSize)
        iconLayer.position = iconCenter
        iconLayer.contentsScale = Double(IconCache.decodedPixelLength) / IconCache.displayPointLength
        iconLayer.contentsGravity = .resizeAspect
        iconLayer.contents = icons.icon(for: identity)
        layer?.addSublayer(iconLayer)
        layersByIdentity[identity] = iconLayer
        return iconLayer
    }

    private func removeLayers(except keptIdentities: Set<ApplicationIdentity>) {
        for (identity, iconLayer) in layersByIdentity where !keptIdentities.contains(identity) {
            iconLayer.removeFromSuperlayer()
            layersByIdentity[identity] = nil
        }
    }

    private func animate(_ keyPath: String, of iconLayer: CALayer, from startValue: Any) {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = startValue
        animation.duration = Self.animationSeconds
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        iconLayer.add(animation, forKey: keyPath)
    }

    private func withoutImplicitAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private static func transform(horizontalOffset: Double, size: Double) -> CATransform3D {
        let scale = size / CarouselGeometry.centeredIconSize
        return CATransform3DScale(CATransform3DMakeTranslation(horizontalOffset, 0, 0), scale, scale, 1)
    }

    // MARK: Clicks

    /// A click that also activates the window must still work, since the panel takes no activation.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Remembers the icon pressed, so the release can tell whether it is a click.
    override func mouseDown(with event: NSEvent) {
        pressedApplication = application(under: event)
    }

    /// Opens only when the press and the release are on the same icon, as a button would.
    override func mouseUp(with event: NSEvent) {
        let releasedApplication = application(under: event)
        defer { pressedApplication = nil }
        guard let releasedApplication, releasedApplication == pressedApplication else { return }
        onOpen?(releasedApplication)
    }

    private func slot(under event: NSEvent) -> CarouselSlot? {
        let point = convert(event.locationInWindow, from: nil)
        return CarouselGeometry.slot(atHorizontal: point.x - iconCenter.x, vertical: point.y - iconCenter.y, in: slots)
    }

    private func application(under event: NSEvent) -> InstalledApplication? {
        slot(under: event).map { applications[$0.index] }
    }

    // MARK: Hover

    /// Highlights the icon under the pointer; the same hit test as a click.
    override func mouseMoved(with event: NSEvent) {
        guard let hoveredSlot = slot(under: event) else {
            hideHoverPlate(isAnimated: true)
            return
        }
        let place = CarouselGeometry.place(offset: hoveredSlot.offset)
        let plate = CarouselGeometry.hoverPlate(forIconSize: place.size)
        withoutImplicitAnimation {
            hoverPlateLayer.bounds = CGRect(x: 0, y: 0, width: plate.size, height: plate.size)
            hoverPlateLayer.position = CGPoint(x: iconCenter.x + place.horizontalOffset, y: iconCenter.y)
            hoverPlateLayer.cornerRadius = plate.cornerRadius
        }
        setHoverPlateOpacity(1, isAnimated: true)
    }

    /// Removes the highlight when the pointer leaves.
    override func mouseExited(with event: NSEvent) {
        hideHoverPlate(isAnimated: true)
    }

    private func hideHoverPlate(isAnimated: Bool) {
        setHoverPlateOpacity(0, isAnimated: isAnimated)
    }

    /// Fades over a short time, except with Reduce Motion or when asked for none.
    private func setHoverPlateOpacity(_ opacity: Float, isAnimated: Bool) {
        guard hoverPlateLayer.opacity != opacity else { return }
        let startOpacity = hoverPlateLayer.presentation()?.opacity ?? hoverPlateLayer.opacity
        withoutImplicitAnimation {
            hoverPlateLayer.removeAllAnimations()
            hoverPlateLayer.opacity = opacity
        }
        guard isAnimated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = startOpacity
        fade.duration = Self.hoverFadeSeconds
        hoverPlateLayer.add(fade, forKey: "opacity")
    }

    /// Only while there is something shown, so a hidden panel receives no mouse events.
    private func startTrackingMouseMoves() {
        guard hoverTrackingArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    private func stopTrackingMouseMoves() {
        guard let hoverTrackingArea else { return }
        removeTrackingArea(hoverTrackingArea)
        self.hoverTrackingArea = nil
    }
}
