import Foundation

/// The addresses Vivarium's pair flow passes through. Pure parsing — no UIKit —
/// so the rules can be checked off-device.
///
/// The flow: the app opens Vivarium's link page and says which Vivarium Reader asked
/// (`from`); once the reader is signed in Vivarium mints a one-time code and
/// sends the browser to `<from>/?bm-link=<code>`. The app never lets that request
/// go out — it reads the code off the address (see `BookMasterLinkSheet`). A site
/// that hands the code on as `vivarium-personal://link?code=<code>` is understood too.
enum BMLinkURL {
    static let scheme = "vivarium-personal"
    /// The one address: the web app at its root, Kindred and Quest Log under it, the bridge and the update feed beside them.
    static let webHost = "vivarium-personal.pages.dev"

    /// Where the flow starts: Vivarium's link page, told which build is asking
    /// (a host Vivarium allows sending the code back to).
    static var start: URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = webHost
        parts.path = "/link/vivarium"
        parts.queryItems = [URLQueryItem(name: "from", value: "https://\(webHost)")]
        return parts.url!
    }

    /// Codes are the hex ids Vivarium mints; anything else is not a code.
    static func plausible(_ code: String) -> Bool {
        let length = code.count
        guard (8...128).contains(length) else { return false }
        return code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// The code in `vivarium-personal://link?code=…`.
    static func code(fromAppURL url: URL) -> String? {
        guard url.scheme == scheme, url.host == "link" else { return nil }
        return value("code", in: url)
    }

    /// The code in Vivarium's return address: `https://<a Vivarium Reader host>/?bm-link=…`
    /// — production, or one of its preview builds.
    static func code(fromReturn url: URL) -> String? {
        guard url.scheme == "https", let host = url.host?.lowercased(),
              host == webHost || host.hasSuffix(".\(webHost)")
        else { return nil }
        return value("bm-link", in: url)
    }

    /// Either shape.
    static func code(from url: URL) -> String? {
        code(fromAppURL: url) ?? code(fromReturn: url)
    }

    /// Whether the link sheet may show this address: Vivarium's own pages. Any
    /// other page the flow tries to open is refused, so the sheet can't be sent
    /// somewhere that asks for a Vivarium password.
    static func isBookMasterPage(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == webHost
    }

    private static func value(_ name: String, in url: URL) -> String? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let value = items.first(where: { $0.name == name })?.value,
              plausible(value)
        else { return nil }
        return value
    }
}
