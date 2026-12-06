import CoreGraphics
import Foundation
import Synchronization
import Testing
import TakeOffCore

extension TemporaryDirectory {
    /// Creates `relativePath` and any folders above it.
    @discardableResult
    func makeFolder(_ relativePath: String) throws -> URL {
        let folder = url.appending(path: relativePath, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Creates a fabricated bundle at `relativePath`; a nil identifier leaves the key out of its Info.plist.
    @discardableResult
    func makeApplication(_ relativePath: String, bundleIdentifier: String? = "test.default") throws -> URL {
        let application = try makeFolder(relativePath)
        try writeInfo(of: relativePath, bundleIdentifier: bundleIdentifier)
        return application
    }

    /// Writes (or rewrites) the Info.plist of the bundle at `relativePath`; a nil identifier leaves the key out.
    func writeInfo(of relativePath: String, bundleIdentifier: String?) throws {
        var information: [String: Any] = ["CFBundleName": "Fabricated"]
        if let bundleIdentifier { information["CFBundleIdentifier"] = bundleIdentifier }
        let data = try PropertyListSerialization.data(fromPropertyList: information, format: .xml, options: 0)
        try makeFolder(relativePath + "/Contents")
        try data.write(to: url.appending(path: relativePath + "/Contents/Info.plist", directoryHint: .notDirectory))
    }

    /// Creates a fabricated bundle that has no identifier; `executable` is written into Info.plist, and the file
    /// is created in Contents/MacOS only when `createsExecutableFile` is true.
    @discardableResult
    func makeScriptApplication(
        _ relativePath: String, executable: String?, createsExecutableFile: Bool = true, extraInformation: [String: Any] = [:]
    ) throws -> URL {
        let application = try makeFolder(relativePath)
        var information: [String: Any] = ["CFBundleName": "Script"]
        if let executable { information["CFBundleExecutable"] = executable }
        information.merge(extraInformation) { _, new in new }
        let data = try PropertyListSerialization.data(fromPropertyList: information, format: .xml, options: 0)
        try makeFolder(relativePath + "/Contents/MacOS")
        try data.write(to: url.appending(path: relativePath + "/Contents/Info.plist", directoryHint: .notDirectory))
        if createsExecutableFile, let executable, !executable.isEmpty, !executable.contains("/") {
            try Data("#!/bin/sh\n".utf8).write(to: url.appending(path: relativePath + "/Contents/MacOS/" + executable, directoryHint: .notDirectory))
        }
        return application
    }

    /// Sets the hidden flag on the link itself (not on what it points at) and says whether it is set.
    func setHiddenFlag(onLinkAt relativePath: String) throws -> Bool {
        let path = self.path(relativePath)
        guard lchflags(path, UInt32(UF_HIDDEN)) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var information = stat()
        guard lstat(path, &information) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return information.st_flags & UInt32(UF_HIDDEN) != 0
    }

    /// Sets the hidden flag on a folder or app (not following links) and says whether it is set.
    func setHiddenFlag(onItemAt relativePath: String) throws -> Bool { try setHiddenFlag(onLinkAt: relativePath) }

    /// Creates a symbolic link at `relativePath` pointing to `target`.
    @discardableResult
    func makeLink(_ relativePath: String, to target: URL) throws -> URL {
        let link = url.appending(path: relativePath, directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        return link
    }

    func path(_ relativePath: String) -> String {
        url.appending(path: relativePath).path(percentEncoded: false)
    }
}

/// A one-slot-at-a-time mailbox so tests can wait for an event with a bounded wait, never an unbounded one.
final class Mailbox<Element: Sendable>: Sendable {
    private struct State {
        var buffered: [Element] = []
        var waiter: CheckedContinuation<Element?, Never>?
    }

    private let state = Mutex(State())

    func send(_ element: Element) {
        let waiter = state.withLock { state -> CheckedContinuation<Element?, Never>? in
            guard let waiter = state.waiter else {
                state.buffered.append(element)
                return nil
            }
            state.waiter = nil
            return waiter
        }
        waiter?.resume(returning: element)
    }

    /// The next element, or nil when none arrives within `timeout`.
    func next(timeout: Duration = .seconds(5)) async -> Element? {
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            let waiter = state.withLock { state -> CheckedContinuation<Element?, Never>? in
                defer { state.waiter = nil }
                return state.waiter
            }
            waiter?.resume(returning: nil)
        }
        defer { watchdog.cancel() }
        return await withCheckedContinuation { continuation in
            let ready = state.withLock { state -> Element? in
                if !state.buffered.isEmpty { return state.buffered.removeFirst() }
                state.waiter = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}

/// A square bitmap of the size the icon cache budgets for.
func makeTestImage(pixelLength: Int = 256) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil, width: pixelLength, height: pixelLength, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    return try #require(context.makeImage())
}

/// Runs `operation` and reports whether it finished within `timeout`; a hang becomes a failed check, not a stuck run.
@MainActor
func finishes(within timeout: Duration = .seconds(5), _ operation: @escaping @MainActor () async -> Void) async -> Bool {
    let done = Mailbox<Bool>()
    Task { @MainActor in
        await operation()
        done.send(true)
    }
    return await done.next(timeout: timeout) == true
}
