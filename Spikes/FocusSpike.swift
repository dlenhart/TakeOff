// Throwaway spike: answers by hand whether focus, outside clicks and app activation work
// for a non-activating panel summoned by a global hotkey. Delete after the checks pass.
import AppKit
import Carbon.HIToolbox

// MARK: - Logging

func logEvent(_ label: String, _ message: String) {
    print("[\(label)] \(message)")
    fflush(stdout)
}

func failSetup(_ message: String) -> Never {
    FileHandle.standardError.write(Data("SETUP FAILED: \(message)\n".utf8))
    exit(1)
}

// MARK: - Panel

final class SpikePanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Esc from the text field's editor arrives here via the responder chain.
    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

/// Prints scroll phases so check 6 can see gesture and momentum phases from a Magic Mouse.
final class ScrollProbeView: NSView {
    override func scrollWheel(with event: NSEvent) {
        logEvent("check6-scroll",
                 "phase=\(event.phase.rawValue) momentumPhase=\(event.momentumPhase.rawValue) "
                 + "deltaX=\(event.scrollingDeltaX) deltaY=\(event.scrollingDeltaY) "
                 + "isPrecise=\(event.hasPreciseScrollingDeltas)")
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.quaternaryLabelColor.setFill()
        dirtyRect.fill()
    }
}

// MARK: - Controller

final class SpikeController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private let panel: SpikePanel
    private let statusItem: NSStatusItem
    private let textField = NSTextField(frame: NSRect(x: 20, y: 204, width: 420, height: 34))
    private let typedEchoLabel = NSTextField(labelWithString: "You typed: ")
    private var workspaceActivationObserver: NSObjectProtocol?
    /// When true, losing key status is logged but does not hide, so check 3 exercises the global monitor alone.
    private let isMonitorOnlyMode = ProcessInfo.processInfo.environment["FOCUS_SPIKE_MONITOR_ONLY"] == "1"
    private var globalMouseDownMonitor: Any?
    private var localMouseDownMonitor: Any?

    /// Whether the panel was visible at the instant the status item was pressed. Captured by a
    /// local monitor, which runs before AppKit processes the click (and before any key-status
    /// change it causes), so the action cannot mistake "hidden by this very click" for "was closed".
    private var statusItemMouseDownSnapshot: (isPanelVisible: Bool, eventTimestamp: TimeInterval)?

    override init() {
        panel = SpikePanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 290),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered,
                           defer: false)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configurePanel()
        configureStatusItem()
        installMouseMonitors()
        installWorkspaceActivationObserver()
    }

    // MARK: Setup

    private func configurePanel() {
        panel.level = .statusBar
        // Forced light appearance: the field has a forced white background, and dark mode would draw
        // the insertion point and placeholder in light colors that vanish on it.
        panel.appearance = NSAppearance(named: .aqua)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = NSColor.windowBackgroundColor
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.onEscape = { [weak self] in
            logEvent("check1-3", "cancelOperation (Esc) reached the panel; hiding")
            self?.hidePanel(reason: "Esc pressed", label: "check1-3")
        }

        let typeHereLabel = NSTextField(labelWithString: "Type here:")
        typeHereLabel.frame = NSRect(x: 20, y: 244, width: 420, height: 22)
        typeHereLabel.font = NSFont.boldSystemFont(ofSize: 14)

        // Explicit colors and border so the field cannot be mistaken for invisible in light or dark appearance.
        textField.font = NSFont.systemFont(ofSize: 18)
        textField.isEditable = true
        textField.isSelectable = true
        textField.isBezeled = true
        textField.bezelStyle = .squareBezel
        textField.drawsBackground = true
        textField.backgroundColor = NSColor.white
        textField.textColor = NSColor.black
        textField.placeholderString = "Type here (check 1 and 2)"
        textField.delegate = self

        typedEchoLabel.frame = NSRect(x: 20, y: 158, width: 420, height: 36)
        typedEchoLabel.font = NSFont.boldSystemFont(ofSize: 24)
        typedEchoLabel.lineBreakMode = .byTruncatingTail

        let openSafariButton = NSButton(title: "Open Safari", target: self, action: #selector(openSafari))
        openSafariButton.frame = NSRect(x: 20, y: 118, width: 120, height: 30)

        let scrollProbeView = ScrollProbeView(frame: NSRect(x: 20, y: 36, width: 420, height: 72))
        let scrollLabel = NSTextField(labelWithString: "Swipe here (check 6)")
        scrollLabel.frame = NSRect(x: 10, y: 26, width: 400, height: 20)
        scrollLabel.alignment = .center
        scrollProbeView.addSubview(scrollLabel)

        let contentView = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        let typingDisclaimerLabel = NSTextField(labelWithString:
            "Typing only tests focus; it does not search or open anything.")
        typingDisclaimerLabel.frame = NSRect(x: 20, y: 10, width: 420, height: 16)
        typingDisclaimerLabel.font = NSFont.systemFont(ofSize: 10)
        typingDisclaimerLabel.textColor = NSColor.secondaryLabelColor

        contentView.addSubview(typeHereLabel)
        contentView.addSubview(textField)
        contentView.addSubview(typedEchoLabel)
        contentView.addSubview(typingDisclaimerLabel)
        contentView.addSubview(openSafariButton)
        contentView.addSubview(scrollProbeView)
        panel.contentView = contentView
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { failSetup("status item has no button") }
        button.title = "T"
        button.target = self
        button.action = #selector(statusItemPressed)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    private func installMouseMonitors() {
        // Global monitors see only events bound for other apps, and mouse-down needs no permission.
        globalMouseDownMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            guard let self else { return }
            logEvent("check3", "global mouse-down monitor fired: eventType=\(event.type.rawValue) "
                     + "panelIsVisible=\(self.panel.isVisible) (logged before any hide)")
            self.hidePanel(reason: "global mouse-down monitor", label: "check3")
        }
        guard globalMouseDownMonitor != nil else { failSetup("global mouse-down monitor was not installed") }

        localMouseDownMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else { return event }
            let isStatusItemClick = event.window != nil && event.window === self.statusItem.button?.window
            if isStatusItemClick {
                self.statusItemMouseDownSnapshot = (self.panel.isVisible, event.timestamp)
                logEvent("check4", "status item mouse-down; panel visible at that instant = \(self.panel.isVisible)")
            }
            return event
        }
        guard localMouseDownMonitor != nil else { failSetup("local mouse-down monitor was not installed") }
    }

    private func installWorkspaceActivationObserver() {
        workspaceActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { notification in
            let activatedApplication = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            logEvent("activation", "newly active app: \(activatedApplication?.bundleIdentifier ?? "nil")")
        }
    }

    private var frontmostBundleIdentifier: String {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil"
    }

    private var firstResponderClassName: String {
        guard let firstResponder = panel.firstResponder else { return "nil" }
        return String(describing: type(of: firstResponder))
    }

    // MARK: Show and hide

    func togglePanel(label: String) {
        if panel.isVisible {
            hidePanel(reason: "toggled closed", label: label)
            return
        }
        showPanel(label: label)
    }

    private func showPanel(label: String) {
        let pointerLocation = NSEvent.mouseLocation
        let screenUnderPointer = NSScreen.screens.first { NSMouseInRect(pointerLocation, $0.frame, false) }
            ?? NSScreen.main
        guard let screen = screenUnderPointer else { failSetup("no screen available") }

        let panelSize = panel.frame.size
        let origin = NSPoint(x: screen.frame.midX - panelSize.width / 2,
                             y: screen.frame.midY - panelSize.height / 2 + screen.frame.height * 0.15)
        panel.setFrameOrigin(origin)
        textField.stringValue = ""
        typedEchoLabel.stringValue = "You typed: "
        logEvent(label, "show requested: trigger=\(label); appIsActive=\(NSApp.isActive); "
                 + "frontmostBefore=\(frontmostBundleIdentifier)")
        panel.makeKeyAndOrderFront(nil)
        let didBecomeFirstResponder = panel.makeFirstResponder(textField)
        logEvent(label, "shown on screen \(screen.localizedName); isKey=\(panel.isKeyWindow); "
                 + "appIsActive=\(NSApp.isActive); frontmostAfter=\(frontmostBundleIdentifier); "
                 + "makeFirstResponder=\(didBecomeFirstResponder); firstResponder=\(firstResponderClassName)")
    }

    private func hidePanel(reason: String, label: String) {
        guard panel.isVisible else { return }
        logEvent(label, "about to hide: appIsActive=\(NSApp.isActive); frontmost=\(frontmostBundleIdentifier)")
        panel.orderOut(nil)
        logEvent(label, "hidden because of \(reason)")
    }

    // MARK: Actions

    @objc private func statusItemPressed() {
        // Consumed on every use so a stale snapshot (e.g. after dragging off the icon) never decides a later action.
        let snapshot = statusItemMouseDownSnapshot
        statusItemMouseDownSnapshot = nil
        let event = NSApp.currentEvent
        // The snapshot only counts if it belongs to the very mouse-down that triggered this action;
        // the button sends its action on mouse-down (sendAction(on:) above), so the timestamps match.
        let isMouseDownEvent = event?.type == .leftMouseDown || event?.type == .rightMouseDown
        let isSnapshotForThisEvent = isMouseDownEvent && snapshot?.eventTimestamp == event?.timestamp
        let wasPanelVisible = isSnapshotForThisEvent ? (snapshot?.isPanelVisible ?? panel.isVisible) : panel.isVisible
        if !isSnapshotForThisEvent {
            logEvent("check4", "WARNING: status item action without a matching mouse-down snapshot "
                     + "(accessibility press, keyboard, performClick, or stale snapshot); "
                     + "falling back to panel.isVisible=\(panel.isVisible)")
        }
        let isMenuRequest = event?.type == .rightMouseDown || (event?.modifierFlags.contains(.control) ?? false)
        if isMenuRequest {
            hidePanel(reason: "status item menu requested", label: "check4")
            showQuitMenu()
            return
        }
        if wasPanelVisible {
            hidePanel(reason: "status item clicked while open", label: "check4")
            return
        }
        showPanel(label: "check4")
    }

    private func showQuitMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Focus Spike", action: #selector(quit), keyEquivalent: "").target = self
        // Assigning the menu only for this click keeps plain left clicks routed to our action.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func openSafari() {
        // Hidden before activation so the panel cannot hold or steal focus from the app being opened.
        hidePanel(reason: "Open Safari pressed", label: "check5")
        guard let safariURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") else {
            logEvent("check5", "ERROR: Safari URL not found")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: safariURL, configuration: configuration) { application, error in
            logEvent("check5", "openApplication completed: app=\(String(describing: application?.bundleIdentifier)) "
                     + "error=\(String(describing: error))")
        }
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ notification: Notification) {
        typedEchoLabel.stringValue = "You typed: \(textField.stringValue)"
        // Count only: the typed text itself is never logged.
        logEvent("check1-2", "text changed; characterCount=\(textField.stringValue.count)")
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        logEvent("check1-3", "panel gained key status")
    }

    func windowDidResignKey(_ notification: Notification) {
        logEvent("check1-3", "panel lost key status; panelIsVisible=\(panel.isVisible); "
                 + "hidesOnKeyLoss=\(!isMonitorOnlyMode)")
        if isMonitorOnlyMode { return }
        hidePanel(reason: "losing key status", label: "check1-3")
    }
}

// MARK: - Hotkey

enum HotKeyRegistrar {
    static var onHotKeyPressed: (() -> Void)?
    private static var hotKeyReference: EventHotKeyRef?

    static func registerCommandShiftSpace() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            HotKeyRegistrar.onHotKeyPressed?()
            return noErr
        }, 1, &eventType, nil, nil)
        guard installStatus == noErr else { failSetup("InstallEventHandler returned \(installStatus)") }

        let hotKeyID = EventHotKeyID(signature: OSType(0x5452_534B), id: 1) // 'TRSK'
        let registerStatus = RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | shiftKey), hotKeyID,
                                                 GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive),
                                                 &hotKeyReference)
        logEvent("hotkey", "RegisterEventHotKey OSStatus = \(registerStatus)")
        guard registerStatus == noErr else { failSetup("RegisterEventHotKey returned \(registerStatus)") }
    }
}

// MARK: - Entry point

setvbuf(stdout, nil, _IOLBF, 0)
let application = NSApplication.shared
guard application.setActivationPolicy(.accessory) else { failSetup("could not set accessory policy") }

let controller = SpikeController()
HotKeyRegistrar.onHotKeyPressed = { controller.togglePanel(label: "hotkey") }
HotKeyRegistrar.registerCommandShiftSpace()

print("""
Focus spike running. Cmd+Shift+Space or the menu bar "T" toggles the panel. Checks:
  1. Type in a document, summon, type, Esc, keep typing: text lands back in the document.
  2. The same over a full-screen app and on a second Space.
  3. Click desktop (Finder active and not), another window, the Dock: panel hides.
  4. Click the menu bar icon while open: it hides and stays hidden.
  5. Open Safari while running, hidden, and minimized: it comes forward each time.
  6. Swipe on the Magic Mouse over the panel's grey area: phases print.
  7. macOS asks for no permission.
Right-click or Control-click the menu bar icon to Quit.
""")
logEvent("mode", ProcessInfo.processInfo.environment["FOCUS_SPIKE_MONITOR_ONLY"] == "1"
         ? "MONITOR-ONLY: key loss is logged but does NOT hide; only the global mouse-down monitor, Esc or toggles hide"
         : "NORMAL: panel also hides on losing key status (set FOCUS_SPIKE_MONITOR_ONLY=1 to test check 3 monitor alone)")
application.run()
