import Foundation

/// Count phrases that agree with their number through automatic grammar agreement, so a page
/// shows "1 word" and "2 words" from one string. Built with `AttributedString`, which applies
/// the inflection markup; `String(localized:)` leaves it in the text.
public enum CountText {
    public static func spaces(_ count: Int) -> String {
        inflected("^[\(count) space](inflect: true)")
    }

    public static func words(_ count: Int) -> String {
        inflected("^[\(count) word](inflect: true)")
    }

    public static func matches(_ count: Int) -> String {
        inflected("^[\(count) match](inflect: true)")
    }

    /// Find in Project's summary: how many matches, and in how many files.
    public static func matches(_ count: Int, inFiles files: Int) -> String {
        inflected("\(count) in ^[\(files) file](inflect: true)")
    }

    /// The lines a diff leaves out between changes.
    public static func unchangedLines(_ count: Int) -> String {
        inflected("^[\(count) unchanged line](inflect: true)")
    }

    /// What restoring a version changes: the lines it removes and the lines it brings back.
    public static func restoringLines(added: Int, removed: Int) -> String {
        inflected(
            "Restoring removes ^[\(added) line](inflect: true) and brings back ^[\(removed) line](inflect: true)")
    }

    private static func inflected(_ value: String.LocalizationValue) -> String {
        String(AttributedString(localized: value).characters)
    }
}
