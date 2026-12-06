import ServiceManagement

/// Launch at login: `SMAppService.mainApp`, or a fake in tests.
@MainActor
protocol LoginItem {
    /// The current status.
    var status: SMAppService.Status { get }
    /// Turns it on; throws if macOS refuses (e.g. under `swift run`).
    func register() throws
    /// Turns it off.
    func unregister() throws
}

extension SMAppService: LoginItem {}
