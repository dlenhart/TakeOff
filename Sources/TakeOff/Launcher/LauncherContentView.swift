import AppKit
import TakeOffCore

/// The panel's content: carousel, selected name, search pill, and the bottom-row buttons.
@MainActor
final class LauncherContentView: NSView {
    /// The icons.
    let carousel: CarouselView
    /// The search field.
    let searchField = NSTextField(string: "")
    /// Called when the clear button is clicked.
    var onClearButton: (() -> Void)?
    /// Called when the gear is clicked.
    var onSettingsButton: (() -> Void)?
    /// The Settings gear; internal so tests can click it.
    let settingsButton = NSButton()
    /// Called when the info button is clicked.
    var onInfoButton: (() -> Void)?
    /// The help button; internal so tests can click it.
    let infoButton = NSButton()

    private let titleLabel = NSTextField(labelWithString: "")
    private let folderLabel = NSTextField(labelWithString: "")
    private let clearButton = NSButton()
    private let versionLabel = MouseTransparentLabel(labelWithString: UserText.Launcher.versionLabelForRunningApp)
    private var shownLabel: SelectionLabel?

    /// Creates the view.
    init(icons: IconCache) {
        let frame = NSRect(origin: .zero, size: LauncherLayout.panelSize)
        carousel = CarouselView(
            frame: frame, iconCenter: CGPoint(x: LauncherLayout.panelSize.width / 2, y: LauncherLayout.panelSize.height - LauncherLayout.iconCenterFromTop), icons: icons)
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

    /// Top-left origin, matching `LauncherLayout`.
    override var isFlipped: Bool { true }

    /// Shows `content`.
    func show(_ content: LauncherContent, isAnimated: Bool) {
        showLabel(SelectionLabel(content))
        guard case .carousel(let session) = content else {
            carousel.clear()
            return
        }
        carousel.show(session, isAnimated: isAnimated)
    }

    /// Empties the field without a change notification, and hides the clear button.
    func clearSearchText() {
        searchField.stringValue = ""
        showClearButton(isTextPresent: false)
    }

    /// Shows the clear button only while there's text.
    func showClearButton(isTextPresent: Bool) {
        clearButton.isHidden = !isTextPresent
    }

    @objc private func clearButtonClicked() {
        onClearButton?()
    }

    // Skips unchanged text so scrolling within one item doesn't relayout.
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
        let pill = Self.makeSearchPill()
        configureSearchField()
        pill.addSubview(searchField)
        configureClearButton()
        pill.addSubview(clearButton)
        addSubview(pill)
    }

    private static func makeSearchPill() -> NSView {
        let pill = NSView(frame: LauncherLayout.searchPillFrame)
        pill.wantsLayer = true
        pill.layer?.backgroundColor = TakeOffColors.raisedSurface.cgColor
        pill.layer?.cornerRadius = LauncherLayout.searchPillCornerRadius
        return pill
    }

    private func configureSearchField() {
        searchField.font = .systemFont(ofSize: LauncherLayout.searchFontSize)
        searchField.textColor = TakeOffColors.primaryText
        searchField.alignment = .center
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.usesSingleLineMode = true
        searchField.cell?.isScrollable = true
        // Completion would steal Tab and Return.
        searchField.isAutomaticTextCompletionEnabled = false
        searchField.placeholderAttributedString = Self.placeholder
        let height = searchField.intrinsicContentSize.height
        // Equal margins keep the text centred while leaving room for the clear button.
        let pillSize = LauncherLayout.searchPillFrame.size
        let inset = LauncherLayout.searchFieldHorizontalInset
        searchField.frame = NSRect(x: inset, y: (pillSize.height - height) / 2, width: pillSize.width - 2 * inset, height: height)
    }

    // Added last so the buttons sit on top for hit-testing.
    private func addSettingsButton() {
        configureBottomRowButton(
            settingsButton, symbol: AppConstants.Symbols.settings, label: UserText.Launcher.settingsButton,
            action: #selector(settingsButtonClicked), frame: LauncherLayout.settingsButtonFrame)
        addSubview(settingsButton)
        configureBottomRowButton(
            infoButton, symbol: AppConstants.Symbols.help, label: UserText.Launcher.helpButton,
            action: #selector(infoButtonClicked), frame: LauncherLayout.infoButtonFrame)
        addSubview(infoButton)
    }

    private func configureClearButton() {
        clearButton.image = NSImage(systemSymbolName: AppConstants.Symbols.clearSearch, accessibilityDescription: UserText.Launcher.clearSearch)
        clearButton.contentTintColor = .secondaryLabelColor
        configureIconButton(clearButton, action: #selector(clearButtonClicked), frame: LauncherLayout.clearButtonFrame)
        clearButton.isHidden = true
    }

    private func configureBottomRowButton(_ button: NSButton, symbol: String, label: String, action: Selector, frame: NSRect) {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.image = image?.withSymbolConfiguration(.init(pointSize: LauncherLayout.bottomRowSymbolPointSize, weight: .regular))
        button.contentTintColor = TakeOffColors.mutedText
        button.toolTip = label
        configureIconButton(button, action: action, frame: frame)
    }

    /// A borderless image button that leaves the cursor in the search field.
    private func configureIconButton(_ button: NSButton, action: Selector, frame: NSRect) {
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.refusesFirstResponder = true
        button.target = self
        button.action = action
        button.frame = frame
    }

    @objc private func settingsButtonClicked() {
        onSettingsButton?()
    }

    @objc private func infoButtonClicked() {
        onInfoButton?()
    }

    private func addVersionLabel() {
        versionLabel.font = .systemFont(ofSize: LauncherLayout.versionFontSize)
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.sizeToFit()
        let size = versionLabel.frame.size
        versionLabel.frame.origin = NSPoint(x: LauncherLayout.panelSize.width - LauncherLayout.cornerInset - size.width,
            y: LauncherLayout.panelSize.height - LauncherLayout.cornerInset - size.height)
        addSubview(versionLabel)
    }

    private static var placeholder: NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        return NSAttributedString(string: UserText.Launcher.searchPlaceholder, attributes: [
            .font: NSFont.systemFont(ofSize: LauncherLayout.searchFontSize), .foregroundColor: TakeOffColors.mutedText, .paragraphStyle: paragraphStyle,
        ])
    }
}

/// A label that lets clicks through.
private final class MouseTransparentLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
