import Carbon.HIToolbox
import Foundation
import ServiceManagement
@testable import TakeOff

/// Stands for Carbon's hot key table: records each call and refuses the combinations it is told to.
@MainActor
final class FakeHotKeyRegistrar {
    /// "register" and "unregister", in call order.
    var events: [String] = []
    /// Combinations whose registration fails as if another app held them.
    var refusedShortcuts: [Shortcut] = []
    private(set) var registeredShortcuts: [OpaquePointer: Shortcut] = [:]
    private var nextReference = 1

    /// The combinations registered now.
    var registered: [Shortcut] { Array(registeredShortcuts.values) }

    func register(_ shortcut: Shortcut) throws -> EventHotKeyRef {
        events.append("register")
        if refusedShortcuts.contains(shortcut) { throw ShortcutError.unavailable(status: OSStatus(eventHotKeyExistsErr)) }
        guard let reference = OpaquePointer(bitPattern: nextReference) else { fatalError("no fake reference") }
        nextReference += 1
        registeredShortcuts[reference] = shortcut
        return reference
    }

    func unregister(_ reference: EventHotKeyRef) {
        events.append("unregister")
        precondition(registeredShortcuts.removeValue(forKey: reference) != nil, "unregistered a reference that is not registered")
    }

    func makeGlobalShortcut() -> GlobalShortcut {
        GlobalShortcut(register: { try self.register($0) }, unregister: { self.unregister($0) })
    }
}

/// Stands for `SMAppService.mainApp`.
@MainActor
final class FakeLoginItem: LoginItem {
    var status: SMAppService.Status = .notRegistered
    var registerError: (any Error)?
    /// The status `register` leaves when it succeeds.
    var statusAfterRegistering: SMAppService.Status = .enabled

    func register() throws {
        if let registerError { throw registerError }
        status = statusAfterRegistering
    }

    func unregister() throws {
        status = .notRegistered
    }
}

/// A preferences domain of its own, deleted when released, so tests never touch TakeOff's real preferences.
///
/// The suite name is an absolute path in the temporary directory, which makes Foundation keep the domain's
/// plist there. A named suite would be written to ~/Library/Preferences by cfprefsd, and stays there even
/// after `removePersistentDomain`, which only empties it.
final class TemporaryDefaults {
    let suiteName = NSTemporaryDirectory() + "TakeOffTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        guard let defaults = UserDefaults(suiteName: suiteName) else { fatalError("no test defaults") }
        self.defaults = defaults
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(atPath: suiteName + ".plist")
    }
}

/// Settings over fakes, with every alert recorded.
@MainActor
final class SettingsFixture {
    let registrar = FakeHotKeyRegistrar()
    let loginItem = FakeLoginItem()
    let temporaryDefaults = TemporaryDefaults()
    let globalShortcut: GlobalShortcut
    var alerts: [String] = []
    private(set) lazy var problems = ProblemReporter(presentAlert: { [weak self] in self?.alerts.append($0) })
    private(set) lazy var settings = Settings(
        defaults: temporaryDefaults.defaults, globalShortcut: globalShortcut, problems: problems, loginItem: loginItem)

    var defaults: UserDefaults { temporaryDefaults.defaults }
    var storedValue: Any? { defaults.object(forKey: Settings.shortcutDefaultsKey) }

    init() {
        globalShortcut = registrar.makeGlobalShortcut()
    }

    func store(_ shortcut: Shortcut) throws {
        defaults.set(try JSONEncoder().encode(shortcut), forKey: Settings.shortcutDefaultsKey)
    }
}

/// Command-Option-K, a combination other than the standard one.
func makeCommandOptionK() throws -> Shortcut {
    try Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(cmdKey | optionKey))
}

/// Control-F5, another valid combination.
func makeControlF5() throws -> Shortcut {
    try Shortcut(keyCode: UInt32(kVK_F5), modifiers: UInt32(controlKey))
}
