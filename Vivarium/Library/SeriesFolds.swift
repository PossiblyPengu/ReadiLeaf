import Foundation

/// Which series the reader has folded away on the Library page, kept between launches as one string. A series is
/// known by its folded key (`SeriesShelf.key`), so "Dune", "dune " and "The Dune" are one fold, and the string is the
/// keys one to a line, sorted — the same set always writes the same string. Pure, so it is checked on Linux.
enum SeriesFolds {
    /// The folded series in a stored string.
    static func keys(_ raw: String) -> Set<String> {
        Set(raw.split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }

    /// The stored string for these series.
    static func raw(_ keys: Set<String>) -> String {
        keys.filter { !$0.isEmpty }.sorted().joined(separator: "\n")
    }

    /// Whether the series is folded. A name with no key — an empty one — is never folded.
    static func isFolded(_ name: String, in raw: String) -> Bool {
        let key = SeriesShelf.key(name)
        return !key.isEmpty && keys(raw).contains(key)
    }

    /// The stored string with this series folded if it was open, open if it was folded.
    static func toggled(_ name: String, in raw: String) -> String {
        let key = SeriesShelf.key(name)
        guard !key.isEmpty else { return raw }
        var folded = keys(raw)
        if !folded.insert(key).inserted { folded.remove(key) }
        return Self.raw(folded)
    }

    /// The stored string with every one of these series folded, or every one opened. The others keep their fold.
    static func setting(_ names: [String], folded: Bool, in raw: String) -> String {
        var all = keys(raw)
        for key in names.map(SeriesShelf.key) where !key.isEmpty {
            if folded { all.insert(key) } else { all.remove(key) }
        }
        return Self.raw(all)
    }

    /// Whether every one of these series is folded — what "Collapse All" and "Expand All" choose between. False for
    /// no series at all.
    static func allFolded(_ names: [String], in raw: String) -> Bool {
        let folded = keys(raw)
        let wanted = names.map(SeriesShelf.key).filter { !$0.isEmpty }
        return !wanted.isEmpty && wanted.allSatisfy(folded.contains)
    }
}
