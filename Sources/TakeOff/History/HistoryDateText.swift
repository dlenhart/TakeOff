import Foundation
import TakeOffCore

/// Raised when a value cannot be written as date text.
enum HistoryDateTextError: Error, Equatable {
    /// The day or instant lies outside years 0001 to 9999, the range the stored format can express.
    case outOfSupportedRange
}

/// Converts between `LaunchDay` and the stored `yyyy-MM-dd` text, plus the set-aside file timestamp.
///
/// Everything is proleptic Gregorian in UTC. The conversion is plain integer arithmetic so it cannot
/// vary with the machine's locale, calendar, or time zone, which would change what a file means.
enum HistoryDateText {
    private static let firstSupportedDay = daysSinceEpoch(year: 1, month: 1, day: 1)
    private static let lastSupportedDay = daysSinceEpoch(year: 9999, month: 12, day: 31)
    private static let secondsPerDay = 86_400
    private static let asciiZero: UInt8 = 48
    private static let asciiHyphen: UInt8 = 45

    /// The stored text for `day`, throwing `outOfSupportedRange` outside years 0001 to 9999.
    static func text(for day: LaunchDay) throws -> String {
        guard (firstSupportedDay...lastSupportedDay).contains(day.daysSinceEpoch) else {
            throw HistoryDateTextError.outOfSupportedRange
        }
        let (year, month, dayOfMonth) = civilDate(fromDaysSinceEpoch: day.daysSinceEpoch)
        return formattedDate(year: year, month: month, day: dayOfMonth)
    }

    /// The day for stored text, or nil unless the text is exactly what `text(for:)` would produce.
    ///
    /// Formatting the result back and comparing rejects impossible dates (2026-02-30), unpadded
    /// fields, and trailing text with one check instead of one rule per mistake.
    static func day(from text: String) -> LaunchDay? {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == asciiHyphen, bytes[7] == asciiHyphen else { return nil }
        let digitPositions = [0, 1, 2, 3, 5, 6, 8, 9]
        guard digitPositions.allSatisfy({ (asciiZero...(asciiZero + 9)).contains(bytes[$0]) }) else { return nil }

        func number(_ range: Range<Int>) -> Int {
            bytes[range].reduce(0) { $0 * 10 + Int($1 - asciiZero) }
        }
        let year = number(0..<4)
        let month = number(5..<7)
        let dayOfMonth = number(8..<10)
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(dayOfMonth) else { return nil }

        let daysSinceEpoch = daysSinceEpoch(year: year, month: month, day: dayOfMonth)
        let day = LaunchDay(daysSinceEpoch: daysSinceEpoch)
        guard (try? Self.text(for: day)) == text else { return nil }
        return day
    }

    /// The UTC `yyyyMMdd'T'HHmmss'Z'` timestamp used in set-aside file names.
    static func timestamp(for date: Date) throws -> String {
        let flooredSeconds = date.timeIntervalSince1970.rounded(.down)
        let minimumSeconds = Double(firstSupportedDay * secondsPerDay)
        let maximumSeconds = Double((lastSupportedDay + 1) * secondsPerDay)
        guard flooredSeconds.isFinite, flooredSeconds >= minimumSeconds, flooredSeconds < maximumSeconds else {
            throw HistoryDateTextError.outOfSupportedRange
        }
        let seconds = Int(flooredSeconds)
        let (days, secondOfDay) = (seconds / secondsPerDay, seconds % secondsPerDay)
        // Floor division: instants before 1970 must land on the earlier day.
        let adjustedDays = secondOfDay < 0 ? days - 1 : days
        let adjustedSecondOfDay = secondOfDay < 0 ? secondOfDay + secondsPerDay : secondOfDay
        let (year, month, dayOfMonth) = civilDate(fromDaysSinceEpoch: adjustedDays)
        let hour = adjustedSecondOfDay / 3600
        let minute = adjustedSecondOfDay % 3600 / 60
        let second = adjustedSecondOfDay % 60
        return formattedDate(year: year, month: month, day: dayOfMonth, separator: "")
            + "T" + twoDigits(hour) + twoDigits(minute) + twoDigits(second) + "Z"
    }

    private static func formattedDate(year: Int, month: Int, day: Int, separator: String = "-") -> String {
        let paddedYear = String(year)
        let yearText = String(repeating: "0", count: max(0, 4 - paddedYear.count)) + paddedYear
        return yearText + separator + twoDigits(month) + separator + twoDigits(day)
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    // Howard Hinnant's days-from-civil algorithm, valid for the proleptic Gregorian calendar.
    private static func daysSinceEpoch(year: Int, month: Int, day: Int) -> Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    // The inverse: Hinnant's civil-from-days algorithm.
    private static func civilDate(fromDaysSinceEpoch daysSinceEpoch: Int) -> (year: Int, month: Int, day: Int) {
        let shiftedDays = daysSinceEpoch + 719_468
        let era = (shiftedDays >= 0 ? shiftedDays : shiftedDays - 146_096) / 146_097
        let dayOfEra = shiftedDays - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }
}
