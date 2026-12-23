import Foundation

// Where the other reader is across the suite, and how the presence line says it — the same wording as
// every other card in the suite (`src/lib/presence.ts` in BookMaster's web): the same app names, the same
// place words, the same "last seen", and where a tap on the line goes from this phone. Foundation only,
// so `Checks/bookmaster` compiles it on Linux.

/// One of the suite's apps, in the words every app names it by.
enum BMSuiteApp: String, CaseIterable, Hashable {
    case bookmaster
    case questLog = "quest-log"
    case kindred
    case vivarium

    var name: String {
        switch self {
        case .bookmaster: return "BookMaster"
        case .questLog: return "Quest Log"
        case .kindred: return "Kindred"
        case .vivarium: return "Vivarium Reader"
        }
    }

    /// An SF Symbol for it.
    var symbol: String {
        switch self {
        case .bookmaster: return "books.vertical"
        case .questLog: return "target"
        case .kindred: return "heart"
        case .vivarium: return "iphone"
        }
    }

    /// Each app's own screens, in the words its heartbeat reports them: BookMaster's `BOOKMASTER_PLACES`,
    /// Quest Log's `QUEST_TABS`, Kindred's `KINDRED_PLACES` and Vivarium Reader's `VIVARIUM_PLACES`.
    var places: [String: String] {
        switch self {
        case .bookmaster:
            return [
                "today": "today", "library": "the library", "book": "a book", "series": "a series",
                "search": "finding a book", "progress": "their progress", "together": "Together",
                "chat": "the chat", "profile": "their profile",
            ]
        case .questLog:
            return [
                "dashboard": "the dashboard", "operations": "missions", "play": "rewards",
                "settings": "settings", "chat": "the chat", "map": "the map",
            ]
        case .kindred:
            return [
                "today": "today’s question", "ask": "questions", "activities": "activities",
                "notes": "notes", "us": "your story", "profile": "settings",
            ]
        case .vivarium:
            return [
                "library": "the library", "reader": "a book", "player": "the player",
                "bookmaster": "the BookMaster tab", "chat": "the chat", "stats": "their stats",
                "settings": "settings",
            ]
        }
    }
}

/// One app's heartbeat for a reader: whether they are there, on what screen, and when they were last there.
struct BMAppPresence: Decodable, Hashable {
    var online = false
    /// The screen's id in that app's own words.
    var place: String?
    /// When they were last there (epoch ms), counting from leaving, as every app does.
    var lastSeenAt = 0

    init(online: Bool = false, place: String? = nil, lastSeenAt: Int = 0) {
        self.online = online
        self.place = place
        self.lastSeenAt = lastSeenAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BMKey.self)
        online = c.bool("online") ?? false
        place = c.string("place")
        lastSeenAt = c.int("lastSeenAt") ?? c.int("last_seen_at") ?? 0
    }
}

/// The one place to say the other reader is: an app they are in right now (the most recently heard from,
/// if two), or else the one they were last seen in.
struct BMWhereabouts: Hashable {
    var app: BMSuiteApp
    var online: Bool
    /// The screen, in words — "the library", "missions".
    var place: String?
    /// The screen's id in that app, for a link to the same place.
    var placeId: String?
    var lastSeenAt: Int
}

/// Where a tap on the presence line goes: one of the web apps in the in-app browser, a chapter of the
/// BookMaster tab, a tab of this app, the chat, or Settings.
enum BMPresenceLink: Equatable {
    /// A chapter of the BookMaster tab.
    case chapter(BMPage)
    /// The shared chat.
    case chat
    /// Quest Log or Kindred, at the page they are on or its front door.
    case web(BMWebApp, URL)
    /// One of this app's tabs.
    case tab(BMPresenceTab)
    /// Settings, over the app.
    case settings
}

/// A tab of Vivarium Reader itself, away from BookMaster's chapters.
enum BMPresenceTab: Hashable {
    case library, reading, bookmaster
}

/// The suite's presence, read and worded the way every app in the suite does.
enum BMPresence {
    /// "just now", "5m ago", "3h ago", "2d ago" — the words every app in the suite uses, the same way.
    static func ago(_ at: Int, now: Int = Int(Date().timeIntervalSince1970 * 1000)) -> String {
        let diff = max(0, now - at)
        if diff < 60_000 { return "just now" }
        if diff < 3_600_000 { return "\(diff / 60_000)m ago" }
        if diff < 86_400_000 { return "\(diff / 3_600_000)h ago" }
        return "\(diff / 86_400_000)d ago"
    }

    /// The one place to say they are: an app they are in right now (the most recently heard from, if two),
    /// or else the one they were last seen in. An app this build does not know is left out, and a screen it
    /// does not know is still there — just not named.
    static func whereabouts(_ apps: [String: BMAppPresence]) -> BMWhereabouts? {
        var best: BMWhereabouts?
        // in the order the server builds them (its own app, Quest Log, Kindred, then the beats pushed in),
        // so two heard from at the same moment name the same one on every page
        for app in BMSuiteApp.allCases {
            guard let p = apps[app.rawValue] else { continue }
            let bestOnline = best?.online ?? false
            let better =
                best == nil || (p.online && !bestOnline)
                || (p.online == bestOnline && p.lastSeenAt > (best?.lastSeenAt ?? 0))
            if better {
                best = BMWhereabouts(
                    app: app, online: p.online, place: p.place.flatMap { app.places[$0] },
                    placeId: p.place, lastSeenAt: p.lastSeenAt
                )
            }
        }
        return best
    }

    /// "In Kindred · notes", or "Last seen 5m ago in Quest Log" — the line all three cards carry.
    static func text(_ where_: BMWhereabouts, now: Int = Int(Date().timeIntervalSince1970 * 1000)) -> String {
        if where_.online {
            return "In \(where_.app.name) · \(where_.place ?? "looking around")"
        }
        return "Last seen \(ago(where_.lastSeenAt, now: now)) in \(where_.app.name)"
    }

    /// Where a tap on the line goes: Quest Log at the tab they are on, in the in-app browser; Kindred at
    /// the same screen, or its front door; BookMaster and this app are here, so a chapter or a tab. An
    /// unknown screen opens the app's front door rather than nothing.
    static func link(_ w: BMWhereabouts) -> BMPresenceLink {
        switch w.app {
        case .questLog:
            return .web(.questLog, questLogUrl(w.online ? w.placeId : nil))
        case .kindred:
            let known = w.placeId.flatMap { BMSuiteApp.kindred.places[$0] }
            let path = w.online && known != nil ? "/kindred/\(w.placeId!)" : "/kindred/today"
            return .web(.kindred, BMWebNav.address(path))
        case .bookmaster:
            switch w.placeId ?? "" {
            case "library", "book": return .chapter(.shelf)
            case "series": return .chapter(.series)
            case "search": return .chapter(.find)
            case "progress": return .chapter(.progress)
            case "together": return .chapter(.together)
            case "chat": return .chat
            case "profile": return .chapter(.profile)
            default: return .chapter(.today)
            }
        case .vivarium:
            switch w.placeId ?? "" {
            case "library": return .tab(.library)
            case "reader", "player": return .tab(.reading)
            case "bookmaster": return .tab(.bookmaster)
            case "chat": return .chat
            case "stats": return .chapter(.progress)
            case "settings": return .settings
            default: return .tab(.library)
            }
        }
    }

    /// Quest Log at the tab they are on: it reads `?tab=` once it has booted, so the line can take you to
    /// the same screen, and an unknown tab — or the chat or the map, which are not tabs it reads — gets
    /// its front door (the web's `questLogUrl`).
    private static func questLogUrl(_ tab: String?) -> URL {
        let tabs = ["dashboard", "operations", "play", "settings"]
        guard let tab, tabs.contains(tab) else { return BMWebNav.address("/quest-log/") }
        return BMWebNav.address("/quest-log/", query: [URLQueryItem(name: "tab", value: tab)])
    }
}
