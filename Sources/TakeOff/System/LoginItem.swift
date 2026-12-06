import ServiceManagement

/// Whether macOS opens TakeOff at login; `SMAppService.mainApp` in the app, a fake in tests.
@MainActor
protocol LoginItem {
    /// What macOS currently does with this login item.
    var status: SMAppService.Status { get }
    /// Asks macOS to open TakeOff at login; throws when it refuses, as it does with no app bundle.
    func register() throws
    /// Asks macOS to stop opening TakeOff at login.
    func unregister() throws
}

extension SMAppService: LoginItem {}
