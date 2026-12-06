import TakeOffCore

/// The words shown to the user when launch history cannot be read or saved: what happened and what to do.
enum HistoryProblemMessage {
    private static let folder = "~/Library/Application Support/TakeOff"

    /// The message for an error from loading or saving history.
    static func text(for error: any Error) -> String {
        guard let historyError = error as? HistoryError else {
            return "TakeOff could not read its launch history (\(error)). It was left untouched and launches will not be saved. "
                + "Check the folder \(folder), then reopen TakeOff."
        }
        switch historyError {
        case .unreadable(let movedTo?):
            return "TakeOff could not read its launch history, so ordering starts over. "
                + "The old file was kept at \(movedTo). New launches are saved; keep or delete the old file."
        case .unreadable(nil):
            return "TakeOff could not read its launch history. It was left untouched and launches will not be saved. "
                + "Check the permissions of the folder \(folder) and that its files are not links, then reopen TakeOff."
        case .fromNewerVersion(let version):
            return "The launch history was written by a newer version of TakeOff (format \(version)). "
                + "It was left untouched and launches will not be saved. Open the newer version of TakeOff instead."
        case .unwritable(let reason):
            return "TakeOff could not save its launch history. \(reason) Counts are kept until TakeOff quits. "
                + "Check the free disk space and the permissions of the folder \(folder)."
        }
    }
}
