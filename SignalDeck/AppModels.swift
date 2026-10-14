import Foundation
import SwiftUI

struct PublisherFeedSource: Identifiable, Hashable {
    let id: String
    let title: String
    let feedURL: URL
}

struct NewsSection: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let url: URL
}

extension NewsSection {
    static let all: [NewsSection] = [
        .init(id: "home", title: L10n.tr("Home"), subtitle: L10n.tr("Latest stories and updates"), icon: "house", url: AppLinks.requiredURL("https://riverheadlocal.com/")),
        .init(id: "news", title: L10n.tr("News"), subtitle: L10n.tr("Town, schools, and public safety"), icon: "newspaper", url: AppLinks.requiredURL("https://riverheadlocal.com/news/")),
        .init(id: "obits", title: L10n.tr("Obituaries"), subtitle: L10n.tr("Recent obituaries"), icon: "heart.text.square", url: AppLinks.requiredURL("https://riverheadlocal.com/obituaries/")),
        .init(id: "traffic", title: L10n.tr("Traffic"), subtitle: L10n.tr("Transit and road alerts"), icon: "car", url: AppLinks.requiredURL("https://riverheadlocal.com/category/traffic-and-transit/")),
        .init(id: "weather", title: L10n.tr("Weather"), subtitle: L10n.tr("Local forecast and advisories"), icon: "cloud.sun", url: AppLinks.requiredURL("https://riverheadlocal.com/category/weather/"))
    ]

    static let feedSources: [PublisherFeedSource] = [
        .init(
            id: "riverheadlocal",
            title: "Riverhead Local",
            feedURL: AppLinks.requiredURL("https://riverheadlocal.com/feed/")
        ),
        .init(
            id: "suffolktimes",
            title: "The Suffolk Times",
            feedURL: AppLinks.requiredURL("https://suffolktimes.timesreview.com/feed/")
        ),
        .init(
            id: "northforksun",
            title: "The Northforker Sun",
            feedURL: AppLinks.requiredURL("https://northforksun.com/feed/")
        )
    ]

    var matchingTerms: [String] {
        switch id {
        case "home":
            return []
        case "news":
            return [
                "news", "town", "riverhead", "school", "schools", "police", "fire", "government",
                "board", "trustee", "supervisor", "county", "court", "business"
            ]
        case "obits":
            return ["obituary", "obituaries", "obit", "memorial", "remembering"]
        case "traffic":
            return ["traffic", "transit", "road", "roads", "closure", "closed", "crash", "lirr", "train"]
        case "weather":
            return ["weather", "forecast", "storm", "snow", "rain", "wind", "advisory", "temperature"]
        default:
            return []
        }
    }

    var featureLabel: String {
        switch id {
        case "home":
            return L10n.tr("Latest")
        case "news":
            return L10n.tr("Civic")
        case "obits":
            return L10n.tr("Community")
        case "traffic":
            return L10n.tr("Transit")
        case "weather":
            return L10n.tr("Forecast")
        default:
            return title
        }
    }

    func matches(_ article: Article) -> Bool {
        if id == "home" {
            return true
        }

        let haystack = ([article.title, article.summary, article.url.absoluteString] + article.topics)
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)

        return matchingTerms.contains { term in
            haystack.contains(
                term.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            )
        }
    }
}

struct Article: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let url: URL
    let publishedAt: Date
    let summary: String
    let topics: [String]

    var primaryTopic: String? {
        topics.first(where: { !$0.isEmpty })
    }

    var sourceLabel: String {
        let host = url.host(percentEncoded: false) ?? url.host ?? url.absoluteString
        let trimmed = host
            .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? url.absoluteString : trimmed
    }

    init(title: String, url: URL, publishedAt: Date, summary: String, topics: [String] = []) {
        self.id = url.absoluteString
        self.title = title
        self.url = url
        self.publishedAt = publishedAt
        self.summary = ""
        self.topics = Article.normalizedTopics(topics)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        url = try container.decode(URL.self, forKey: .url)
        publishedAt = try container.decode(Date.self, forKey: .publishedAt)
        summary = ""
        topics = Article.normalizedTopics(try container.decodeIfPresent([String].self, forKey: .topics) ?? [])
        id = url.absoluteString
    }

    private static func normalizedTopics(_ topics: [String]) -> [String] {
        var seen = Set<String>()

        return topics.compactMap { topic in
            let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanTopic.isEmpty else { return nil }
            let key = cleanTopic.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            guard seen.insert(key).inserted else { return nil }
            return cleanTopic
        }
    }
}

enum RootTab: Hashable {
    case headlines
    case stacks
    case sections
    case community
    case saved
    case more
    case notes
    case recents
    case settings
}

enum DeviceLayout {
    static func contentWidth(for sizeClass: UserInterfaceSizeClass?) -> CGFloat? {
        sizeClass == .regular ? 1180 : nil
    }

    static func readingWidth(for sizeClass: UserInterfaceSizeClass?) -> CGFloat? {
        sizeClass == .regular ? 760 : nil
    }

    static func rowInsets(top: CGFloat, bottom: CGFloat, sizeClass: UserInterfaceSizeClass?) -> EdgeInsets {
        let horizontal = sizeClass == .regular ? 32.0 : 16.0
        return EdgeInsets(top: top, leading: horizontal, bottom: bottom, trailing: horizontal)
    }
}

enum HeadlinesFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case saved = "Saved"
    case unread = "Unread"

    var id: String { rawValue }

    var localizedTitle: String {
        L10n.tr(rawValue)
    }
}

enum HeadlinesSortOrder: String, CaseIterable, Identifiable {
    case newest = "Newest"
    case oldest = "Oldest"
    case topic = "Topic"

    var id: String { rawValue }

    var localizedTitle: String {
        L10n.tr(rawValue)
    }
}

struct IdentifiedURL: Identifiable {
    let id: String
    let url: URL
}

enum SettingsDestination {
    case privacy
    case terms

    var url: URL {
        switch self {
        case .privacy:
            AppLinks.requiredURL("https://riverheadlocal.com/our-standards-values-and-policies/")
        case .terms:
            AppLinks.requiredURL("https://riverheadlocal.com/terms-of-use/")
        }
    }
}
