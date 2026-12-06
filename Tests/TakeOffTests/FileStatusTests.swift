import Foundation
import Testing
@testable import TakeOff

struct FileStatusTests {
    private func makeTemporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FileStatusTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func existingFileIsPresentWithInformation() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "file.txt")
        try Data("x".utf8).write(to: file)

        #expect(try FileStatus.isPresent(atPath: file.path(percentEncoded: false)))
        #expect(try FileStatus.information(atPath: file.path(percentEncoded: false))?.st_size == 1)
    }

    @Test func missingPathIsNotPresent() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(try !FileStatus.isPresent(atPath: folder.appending(path: "missing").path(percentEncoded: false)))
    }

    @Test func pathThroughAFileIsNotPresentRatherThanAnError() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "file.txt")
        try Data().write(to: file)

        // ENOTDIR: a file used as a folder.
        #expect(try !FileStatus.isPresent(atPath: file.path(percentEncoded: false) + "/child"))
    }

    @Test func posixErrorFromCodeKeepsKnownCodesAndFallsBackToEIO() {
        #expect(POSIXError.fromCode(EACCES).code == .EACCES)
        #expect(POSIXError.fromCode(-1).code == .EIO)
    }
}

struct WorkspaceIconRendererTests {
    @Test func rendersASquareImageOfTheRequestedSize() throws {
        let image = try WorkspaceIconRenderer.render(path: "/System/Applications/Calculator.app", pixelLength: 40)
        #expect(image.width == 40)
        #expect(image.height == 40)
    }
}
