import Foundation

/// The Goodreads export on this phone: BookMaster's web file, in the layout Goodreads' importer reads
/// (`functions/_lib/goodreads-export.ts`), fetched through the bridge's export, and the page where Goodreads
/// takes it. The CSV and archive exports stay as they were.
enum BMGoodreadsExport {
    /// Goodreads' Import and Export page — where its importer reads a shelf file back.
    static let page = URL(string: "https://www.goodreads.com/review/import")!

    /// The bridge's own word for the layout (`/vivarium/export?format=goodreads`).
    static let format = "goodreads"

    /// The name BookMaster's web gives the file: `bookmaster-goodreads-YYYY-MM-DD.csv`, the day in UTC.
    static func fileName(now: Date = Date()) -> String {
        "bookmaster-goodreads-\(day.string(from: now)).csv"
    }

    private static let day: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()
}
