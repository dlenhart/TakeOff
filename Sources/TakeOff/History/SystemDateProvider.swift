import Foundation
import TakeOffCore

/// Supplies the real current time; tests substitute a fixed `DateProvider` instead.
struct SystemDateProvider: DateProvider {
    /// The current instant, read from the system clock on every access.
    var currentDate: Date { Date() }
}
