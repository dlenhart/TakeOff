import AppKit
import TakeOffCore

/// Draws the session's icons as layers and turns clicks into open requests.
@MainActor
final class CarouselView: NSView {
    /// Called with the clicked app.
    var onOpen: ((InstalledApplication) -> Void)?

    private static let transformKeyPath = #keyPath(CALayer.transform)
    private static let opacityKeyPath = #keyPath(CALayer.opacity)

    private let icons: IconCache
    private let iconCenter: CGPoint
    private var layersByIdentity: [ApplicationIdentity: CALayer] = [:]
    private var slots: [CarouselSlot] = []
    private var applications: [InstalledApplication] = []
    private var pressedApplication: InstalledApplication?
    /// The highlight behind the hovered icon; transparent when none.
    let hoverPlateLayer = CALayer()
    private var hoverTrackingArea: NSTrackingArea?

    /// `iconCenter` is the centre icon's middle, from the bottom left.
    init(frame: NSRect, iconCenter: CGPoint, icons: IconCache) {
        self.icons = icons
        self.iconCenter = iconCenter
        super.init(frame: frame)
        wantsLayer = true
        // Added first so icons draw over it.
        hoverPlateLayer.backgroundColor = TakeOffColors.hoverPlate.cgColor
        hoverPlateLayer.opacity = 0
        layer?.addSublayer(hoverPlateLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("CarouselView is created in code") }

    /// The apps currently drawn.
    var drawnIdentities: Set<ApplicationIdentity> { Set(layersByIdentity.keys) }

    /// Draws `session`, animating items that stay when `isAnimated`.
    func show(_ session: LauncherSession, isAnimated: Bool) {
        applications = session.layout.applications
        slots = CarouselGeometry.drawnSlots(
            position: session.motion.position, itemCount: applications.count, isLooping: session.layout.isLooping)

        withoutImplicitAnimation {
            removeLayers(except: Set(slots.map { applications[$0.index].identity }))
            for slot in slots { draw(slot, isAnimated: isAnimated) }
        }
        // Icons moved under a still pointer; the plate comes back on the next mouse move.
        hideHoverPlate(isAnimated: false)
        startTrackingMouseMoves()
    }

    /// Removes every icon.
    func clear() {
        applications = []
        slots = []
        pressedApplication = nil
        withoutImplicitAnimation { removeLayers(except: []) }
        hideHoverPlate(isAnimated: false)
        stopTrackingMouseMoves()
    }

    /// Refreshes one icon's picture, if drawn.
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
            // New items slide in from the edge.
            let edgePlace = CarouselGeometry.place(offset: slot.offset < 0 ? -CarouselGeometry.hiddenDistance : CarouselGeometry.hiddenDistance)
            startTransform = Self.transform(horizontalOffset: edgePlace.horizontalOffset, size: edgePlace.size)
            startOpacity = Float(edgePlace.opacity)
        }

        let place = CarouselGeometry.place(offset: slot.offset)
        iconLayer.removeAllAnimations()
        iconLayer.transform = Self.transform(horizontalOffset: place.horizontalOffset, size: place.size)
        iconLayer.opacity = Float(place.opacity)
        guard isAnimated else { return }
        animate(Self.transformKeyPath, of: iconLayer, from: startTransform)
        animate(Self.opacityKeyPath, of: iconLayer, from: startOpacity)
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
        animation.duration = Timing.carouselMoveSeconds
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

    /// The panel never activates, so the first click must count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Remembers the pressed icon.
    override func mouseDown(with event: NSEvent) {
        pressedApplication = application(under: event)
    }

    /// Opens only if press and release hit the same icon, like a button.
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

    /// Highlights the hovered icon, using the same hit test as clicks.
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

    /// Clears the highlight.
    override func mouseExited(with event: NSEvent) {
        hideHoverPlate(isAnimated: true)
    }

    private func hideHoverPlate(isAnimated: Bool) {
        setHoverPlateOpacity(0, isAnimated: isAnimated)
    }

    // Fades unless Reduce Motion is on or `isAnimated` is false.
    private func setHoverPlateOpacity(_ opacity: Float, isAnimated: Bool) {
        guard hoverPlateLayer.opacity != opacity else { return }
        let startOpacity = hoverPlateLayer.presentation()?.opacity ?? hoverPlateLayer.opacity
        withoutImplicitAnimation {
            hoverPlateLayer.removeAllAnimations()
            hoverPlateLayer.opacity = opacity
        }
        guard isAnimated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let fade = CABasicAnimation(keyPath: Self.opacityKeyPath)
        fade.fromValue = startOpacity
        fade.duration = Timing.hoverFadeSeconds
        hoverPlateLayer.add(fade, forKey: Self.opacityKeyPath)
    }

    // Only while something is shown, so a hidden panel gets no mouse events.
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
