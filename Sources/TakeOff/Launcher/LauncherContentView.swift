import AppKit
import TakeOffCore

/// The face of the panel: the carousel, the selected name beneath it, and the search pill below that.
@MainActor
final class LauncherContentView: NSView {
    /// The size of the panel in points.
    static let panelSize = LauncherLayout.panelSize

    /// Draws the icons and reports clicks on them.
    let carousel: CarouselView
    /// Where the user types.
    let searchField = NSTextField(string: "")
    /// Called when the button that clears the search text is clicked.
    var onClearButton: (() -> Void)?
    /// Called when the gear button in the bottom-left corner is clicked.
    var onSettingsButton: (() -> Void)?
    /// The gear that opens Settings; internal so tests can click it.
    let settingsButton = NSButton()
    /// Called when the info button, right of the gear, is clicked.
    var onInfoButton: (() -> Void)?
    /// The info button that opens the help window; internal so tests can click it.
    let infoButton = NSButton()

    private let titleLabel = NSTextField(labelWithString: "")
    private let folderLabel = NSTextField(labelWithString: "")
    private let clearButton = NSButton()
    private let versionLabel = MouseTransparentLabel(labelWithString: VersionLabel.textForRunningApp)
    private var shownLabel: SelectionLabel?

    /// Creates the face with its icons taken from `icons`.
    init(icons: IconCache) {
        let frame = NSRect(origin: .zero, size: Self.panelSize)
        carousel = CarouselView(
            frame: frame, iconCenter: CGPoint(x: Self.panelSize.width / 2, y: Self.panelSize.height - LauncherLayout.iconCenterFromTop), icons: icons)
        super.init(frame: frame)
        configureBackground()
        addSubview(carousel)
        addLabel(
            titleLabel, frame: LauncherLayout.titleFrame, font: .systemFont(ofSize: LauncherLayout.titleFontSize, weight: .semibold),
            color: TakeOffColors.primaryText)
        addLabel(
            folderLabel, frame: LauncherLayout.folderFrame, font: .systemFont(ofSize: LauncherLayout.folderFontSize),
            color: TakeOffColors.mutedText)
        addSearchPill()
        addSettingsButton()
        addVersionLabel()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("LauncherContentView is created in code") }

    /// Measured from the top, as the prototype is.
    override var isFlipped: Bool { true }

    /// Shows `content`; a carousel moves over 150 ms when `isAnimated`.
    func show(_ content: LauncherContent, isAnimated: Bool) {
        showLabel(SelectionLabel(content))
        guard case .carousel(let session) = content else {
            carousel.clear()
            return
        }
        carousel.show(session, isAnimated: isAnimated)
    }

    /// Empties the search field without a change notification, and hides the button that clears it.
    func clearSearchText() {
        searchField.stringValue = ""
        showClearButton(isTextPresent: false)
    }

    /// Shows the clear button only while the field has text.
    func showClearButton(isTextPresent: Bool) {
        clearButton.isHidden = !isTextPresent
    }

    @objc private func clearButtonClicked() {
        onClearButton?()
    }

    /// Skips unchanged words, so scrolling within one item lays out no text.
    private func showLabel(_ label: SelectionLabel) {
        guard label != shownLabel else { return }
        shownLabel = label
        titleLabel.stringValue = label.title
        folderLabel.stringValue = label.folder
    }

    private func configureBackground() {
        wantsLayer = true
        layer?.backgroundColor = TakeOffColors.panelBackground.cgColor
        layer?.cornerRadius = LauncherLayout.cornerRadius
        layer?.borderWidth = LauncherLayout.borderWidth
        layer?.borderColor = TakeOffColors.border.cgColor
        layer?.masksToBounds = true
    }

    private func addLabel(_ label: NSTextField, frame: NSRect, font: NSFont, color: NSColor) {
        label.frame = frame
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.font = font
        label.textColor = color
        addSubview(label)
    }

    private func addSearchPill() {
        let pill = NSView(frame: LauncherLayout.searchPillFrame)
        pill.wantsLayer = true
        pill.layer?.backgroundColor = TakeOffColors.raisedSurface.cgColor
        pill.layer?.cornerRadius = 22

        searchField.font = .systemFont(ofSize: 15)
        searchField.textColor = TakeOffColors.primaryText
        searchField.alignment = .center
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.usesSingleLineMode = true
        searchField.cell?.isScrollable = true
        // A suggestion must not take Tab or Return, which move and open.
        searchField.isAutomaticTextCompletionEnabled = false
        searchField.placeholderAttributedString = Self.placeholder
        let height = searchField.intrinsicContentSize.height
        // Equal margins keep the text centered in the pill while leaving the button's end of it free.
        searchField.frame = NSRect(x: 40, y: (44 - height) / 2, width: 220, height: height)
        pill.addSubview(searchField)
        configureClearButton()
        pill.addSubview(clearButton)
        addSubview(pill)
    }

    /// Added after the carousel and the pill so the gear and info buttons are on top of them for hit-testing.
    private func addSettingsButton() {
        configureSettingsButton()
        addSubview(settingsButton)
        configureInfoButton()
        addSubview(infoButton)
    }

    private func configureClearButton() {
        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear search")
        clearButton.imagePosition = .imageOnly
        clearButton.isBordered = false
        clearButton.contentTintColor = .secondaryLabelColor
        // Clicking must leave the typing cursor in the field.
        clearButton.refusesFirstResponder = true
        clearButton.target = self
        clearButton.action = #selector(clearButtonClicked)
        clearButton.frame = NSRect(x: 268, y: 12, width: 20, height: 20)
        clearButton.isHidden = true
    }

    private func configureSettingsButton() {
        let symbol = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")
        settingsButton.image = symbol?.withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        settingsButton.imagePosition = .imageOnly
        settingsButton.isBordered = false
        settingsButton.contentTintColor = TakeOffColors.mutedText
        settingsButton.toolTip = "Settings"
        // Clicking must leave the typing cursor in the search field.
        settingsButton.refusesFirstResponder = true
        settingsButton.target = self
        settingsButton.action = #selector(settingsButtonClicked)
        settingsButton.frame = LauncherLayout.settingsButtonFrame
    }

    @objc private func settingsButtonClicked() {
        onSettingsButton?()
    }

    private func configureInfoButton() {
        let symbol = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "How to use TakeOff")
        infoButton.image = symbol?.withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        infoButton.imagePosition = .imageOnly
        infoButton.isBordered = false
        infoButton.contentTintColor = TakeOffColors.mutedText
        infoButton.toolTip = "How to use TakeOff"
        // Clicking must leave the typing cursor in the search field.
        infoButton.refusesFirstResponder = true
        infoButton.target = self
        infoButton.action = #selector(infoButtonClicked)
        infoButton.frame = LauncherLayout.infoButtonFrame
    }

    @objc private func infoButtonClicked() {
        onInfoButton?()
    }

    private func addVersionLabel() {
        versionLabel.font = .systemFont(ofSize: 11)
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.sizeToFit()
        let size = versionLabel.frame.size
        versionLabel.frame.origin = NSPoint(x: Self.panelSize.width - LauncherLayout.cornerInset - size.width,
            y: Self.panelSize.height - LauncherLayout.cornerInset - size.height)
        addSubview(versionLabel)
    }

    private static var placeholder: NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        return NSAttributedString(string: "Type to filter", attributes: [
            .font: NSFont.systemFont(ofSize: 15), .foregroundColor: TakeOffColors.mutedText, .paragraphStyle: paragraphStyle,
        ])
    }
}

/// A label that lets every mouse event through to what is beneath it.
private final class MouseTransparentLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
