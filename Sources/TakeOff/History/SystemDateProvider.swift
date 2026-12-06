import Foundation
import TakeOffCore

/// The real clock.
struct SystemDateProvider: DateProvider {
    /// Now, read fresh each time.
    var currentDate: Date { Date() }
}
