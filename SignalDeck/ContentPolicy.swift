// Publisher-respect rules shared by every feed path in SignalDeck.
//
// SignalDeck is a commercial app (supported by ads), so it is built to avoid "free riding" on
// publishers' newsgathering (see Associated Press v. Meltwater U.S. Holdings, 931 F. Supp. 2d 537
// (S.D.N.Y. 2013), and the AP v. All Headline News "hot news" settlement). In practice:
//
//   1. Headline-level metadata only: title, source, date, link. No excerpts, ledes, or images.
//   2. Only feeds that publishers themselves syndicate (RSS/Atom). No scraping of web pages.
//   3. Every story links to, and opens, the publisher's own page. No rewrites or substitutes.
//   4. Publisher block-lists are honored everywhere, and the freshness delay applies to Stacks.
//
// See docs/CONTENT_POLICY.md. This is engineering guidance, not legal advice.

import Foundation

enum ContentPolicy {
    /// Feed descriptions / content:encoded are never stored or shown.
    nonisolated static let storesExcerpts = false
    /// Publisher images (enclosures, media:thumbnail) are never stored or shown.
    nonisolated static let storesImages = false
    /// Sources must be RSS/Atom. Scraping HTML list pages is not supported.
    nonisolated static let allowsHTMLScraping = false

    nonisolated static let allowedHostsKey = "app_allowed_publisher_hosts_text"
    nonisolated static let blockedHostsKey = "app_blocked_publisher_hosts_text"
    nonisolated static let freshnessDelayKey = "app_freshness_delay_raw_value"
    nonisolated static let requiredBlockedHosts = ["eastendlocal.com"]

    nonisolated static let notScrapedMessage = "This site has no RSS/Atom feed. SignalDeck only reads feeds that publishers syndicate and does not scrape web pages."

    /// Hostnames from a comma/newline separated settings string, lowercased with any leading "www." removed.
    nonisolated static func normalizedHosts(from text: String) -> [String] {
        text
            .components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                    .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
            }
            .filter { !$0.isEmpty }
    }

    nonisolated static func blockedHosts(defaults: UserDefaults = .standard) -> [String] {
        let stored = defaults.string(forKey: blockedHostsKey) ?? ""
        return Array(Set(normalizedHosts(from: stored)).union(requiredBlockedHosts)).sorted()
    }

    /// True when `urlString`'s host (or a parent domain) is on the block list.
    nonisolated static func isBlocked(_ urlString: String, blocked: [String]? = nil) -> Bool {
        guard let host = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() else {
            return false
        }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return (blocked ?? blockedHosts()).contains { bare == $0 || bare.hasSuffix("." + $0) }
    }

    /// Seconds a headline must age before Stacks shows it (the same "Freshness Delay" setting as Headlines).
    nonisolated static func freshnessDelayInterval(defaults: UserDefaults = .standard) -> TimeInterval {
        switch defaults.string(forKey: freshnessDelayKey) ?? "" {
        case "oneHour": return 60 * 60
        case "threeHours": return 3 * 60 * 60
        case "sixHours": return 6 * 60 * 60
        case "twelveHours": return 12 * 60 * 60
        default: return 0
        }
    }
}
