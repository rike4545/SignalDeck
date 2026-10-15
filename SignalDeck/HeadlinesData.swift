// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class HeadlinesViewModel {
    var articles: [Article] = []
    var isLoading = false
    var errorMessage: String?
    var lastUpdated: Date?
    private var hasLoaded = false

    init() {
        let cached = HeadlinesRepository.loadFromCache()
        articles = cached.articles
        lastUpdated = cached.lastUpdated
    }

    func load(force: Bool) async {
        if hasLoaded && !force { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let payload = try await HeadlinesRepository.refreshAndCache(force: force)
            if payload.articles.isEmpty {
                if articles.isEmpty {
                    errorMessage = L10n.tr("No stories were returned from the feed.")
                }
                hasLoaded = true
                lastUpdated = payload.lastUpdated
                return
            }

            articles = payload.articles
            errorMessage = nil
            lastUpdated = payload.lastUpdated
            hasLoaded = true
        } catch {
            if let fetchError = error as? HeadlinesRepository.FetchError {
                errorMessage = fetchError.localizedDescription
            } else if articles.isEmpty {
                errorMessage = L10n.tr("Check your connection and try again.")
            }
        }
    }
}

enum RSSFeedParser {
    typealias ParsedItem = (title: String, url: URL, publishedAt: Date, summary: String, topics: [String])

    static func parse(data: Data) -> [ParsedItem] {
        let delegate = FeedXMLDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        _ = parser.parse()
        return delegate.items.sorted { $0.publishedAt > $1.publishedAt }
    }

    private final class FeedXMLDelegate: NSObject, XMLParserDelegate {
        var items: [ParsedItem] = []

        private var currentElement = ""
        private var currentTitle = ""
        private var currentLink = ""
        private var currentPubDate = ""
        private var currentDescription = ""
        private var currentCategory = ""
        private var currentCategories: [String] = []
        private var insideItem = false

        private lazy var dateFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "E, d MMM yyyy HH:mm:ss Z"
            return formatter
        }()

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
            currentElement = elementName.lowercased()

            if currentElement == "item" {
                insideItem = true
                currentTitle = ""
                currentLink = ""
                currentPubDate = ""
                currentDescription = ""
                currentCategory = ""
                currentCategories = []
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard insideItem else { return }

            switch currentElement {
            case "title":
                currentTitle += string
            case "link":
                currentLink += string
            case "pubdate":
                currentPubDate += string
            case "description":
                currentDescription += string
            case "category":
                currentCategory += string
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            if insideItem, elementName.lowercased() == "category" {
                let category = Self.clean(currentCategory)
                if !category.isEmpty {
                    currentCategories.append(category)
                }
                currentCategory = ""
            }

            if elementName.lowercased() == "item" {
                insideItem = false

                let cleanTitle = Self.clean(currentTitle)
                let cleanLink = Self.clean(currentLink)

                guard !cleanTitle.isEmpty, let url = URL(string: cleanLink) else {
                    return
                }

                let date = dateFormatter.date(from: Self.clean(currentPubDate)) ?? .distantPast
                items.append((title: cleanTitle, url: url, publishedAt: date, summary: "", topics: currentCategories))
            }
        }

        private static func clean(_ text: String) -> String {
            text
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private static func stripHTML(_ text: String) -> String {
            text
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&#8217;", with: "'")
                .replacingOccurrences(of: "&#8216;", with: "'")
                .replacingOccurrences(of: "&#8220;", with: "\"")
                .replacingOccurrences(of: "&#8221;", with: "\"")
                .replacingOccurrences(of: "&#8230;", with: "...")
                .replacingOccurrences(of: "&#8211;", with: "-")
        }
    }
}

enum HeadlinesRepository {
    struct CachedPayload: Codable {
        let articles: [Article]
        let lastUpdated: Date?
    }

    enum FetchError: LocalizedError {
        case serverStatus(Int)

        var errorDescription: String? {
            switch self {
            case .serverStatus(let code):
                return L10n.format("Server returned %d.", code)
            }
        }
    }

    private static let defaults = UserDefaults.standard
    private static let sharedDefaults = UserDefaults(suiteName: "group.Me.SignalDeck.shared")
    private static let cacheKey = "cached_headlines"
    private static let allowedHostsKey = "app_allowed_publisher_hosts_text"
    private static let blockedHostsKey = "app_blocked_publisher_hosts_text"
    private static let freshnessDelayKey = "app_freshness_delay_raw_value"
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.requestCachePolicy = .reloadRevalidatingCacheData
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 40
        configuration.httpAdditionalHeaders = [
            "User-Agent": "SignalDeck/1.0 (iPhone; iOS)"
        ]
        configuration.urlCache = URLCache(
            memoryCapacity: 12 * 1024 * 1024,
            diskCapacity: 64 * 1024 * 1024,
            diskPath: "riverhead_feed_cache"
        )
        return URLSession(configuration: configuration)
    }()

    static func loadFromCache() -> CachedPayload {
        guard let data = defaults.data(forKey: cacheKey) else {
            return CachedPayload(articles: [], lastUpdated: nil)
        }

        if let decoded = try? JSONDecoder().decode(CachedPayload.self, from: data) {
            return decoded
        }

        if let legacy = try? JSONDecoder().decode([Article].self, from: data) {
            return CachedPayload(articles: legacy, lastUpdated: nil)
        }

        return CachedPayload(articles: [], lastUpdated: nil)
    }

    static func refreshAndCache(force: Bool) async throws -> CachedPayload {
        let parsedItems = try await fetchAllFeedItems(force: force)

        let articles = parsedItems.map { item in
            Article(
                title: item.title,
                url: item.url,
                publishedAt: item.publishedAt,
                summary: item.summary,
                topics: item.topics
            )
        }
        .uniquedByID()
        .filter { isAllowedPublisher($0.url) }
        .filter { hasSatisfiedFreshnessDelay($0.publishedAt) }
        .sorted { $0.publishedAt > $1.publishedAt }

        let payload = CachedPayload(
            articles: articles,
            lastUpdated: articles.isEmpty ? loadFromCache().lastUpdated : .now
        )
        persistCache(payload)
        return payload
    }

    private static func persistCache(_ payload: CachedPayload) {
        guard let encoded = try? JSONEncoder().encode(payload) else { return }
        defaults.set(encoded, forKey: cacheKey)
        sharedDefaults?.set(encoded, forKey: cacheKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "SignalDeckWidget")
    }

    private static func fetchAllFeedItems(force: Bool) async throws -> [RSSFeedParser.ParsedItem] {
        var collectedItems: [RSSFeedParser.ParsedItem] = []
        var capturedError: Error?

        await withTaskGroup(of: Result<[RSSFeedParser.ParsedItem], Error>.self) { group in
            for source in NewsSection.feedSources {
                group.addTask {
                    do {
                        return .success(try await fetchFeedItems(from: source.feedURL, force: force))
                    } catch {
                        return .failure(error)
                    }
                }
            }

            for await result in group {
                switch result {
                case .success(let items):
                    collectedItems.append(contentsOf: items)
                case .failure(let error):
                    if capturedError == nil {
                        capturedError = error
                    }
                }
            }
        }

        if collectedItems.isEmpty, let capturedError {
            throw capturedError
        }

        return collectedItems
    }

    private static func fetchFeedItems(from url: URL, force: Bool) async throws -> [RSSFeedParser.ParsedItem] {
        var request = URLRequest(url: url)
        request.cachePolicy = force ? .reloadIgnoringLocalCacheData : .reloadRevalidatingCacheData
        let (data, response) = try await session.data(for: request)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw FetchError.serverStatus(http.statusCode)
        }

        return RSSFeedParser.parse(data: data)
    }

    private static func isAllowedPublisher(_ url: URL) -> Bool {
        let host = normalizedHost(from: url)
        guard !host.isEmpty else { return false }

        let blockedHosts = normalizedHosts(forKey: blockedHostsKey)
        if blockedHosts.contains(host) {
            return false
        }

        if AppSettingsStore.requiredBlockedHosts.contains(host) {
            return false
        }

        let allowedHosts = normalizedHosts(forKey: allowedHostsKey)
        if allowedHosts.isEmpty {
            return true
        }

        return allowedHosts.contains(host)
    }

    private static func hasSatisfiedFreshnessDelay(_ publishedAt: Date) -> Bool {
        let option = FreshnessDelayOption(rawValue: defaults.string(forKey: freshnessDelayKey) ?? "") ?? .none
        guard option.delayInterval > 0 else { return true }
        guard publishedAt > .distantPast else { return true }
        return Date().timeIntervalSince(publishedAt) >= option.delayInterval
    }

    private static func normalizedHosts(forKey key: String) -> Set<String> {
        let rawText = defaults.string(forKey: key) ?? ""
        let parts = rawText.components(separatedBy: CharacterSet(charactersIn: ",\n"))
        return Set(parts.map { part in
            part
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
        }.filter { !$0.isEmpty })
    }

    private static func normalizedHost(from url: URL) -> String {
        (url.host(percentEncoded: false) ?? url.host ?? "")
            .lowercased()
            .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
    }
}

private extension Array where Element == Article {
    func uniquedByID() -> [Article] {
        var seen = Set<String>()
        return filter { article in
            seen.insert(article.id).inserted
        }
    }
}

@MainActor
@Observable
final class SavedArticlesStore {
    private(set) var savedArticles: [Article] = []
    private(set) var savedIDs: Set<String> = []

    private let defaults: UserDefaults
    private let storageKey: String

    init(defaults: UserDefaults = .standard, storageKey: String = "saved_articles") {
        self.defaults = defaults
        self.storageKey = storageKey
        loadFromStorage()
    }

    func contains(_ article: Article) -> Bool {
        savedIDs.contains(article.id)
    }

    func toggle(_ article: Article) {
        if contains(article) {
            remove(article)
        } else {
            save(article)
        }
    }

    func remove(_ article: Article) {
        savedArticles.removeAll(where: { $0.id == article.id })
        savedIDs.remove(article.id)
        persist()
    }

    private func save(_ article: Article) {
        guard !contains(article) else { return }
        savedArticles.insert(article, at: 0)
        savedIDs.insert(article.id)
        persist()
    }

    private func loadFromStorage() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Article].self, from: data) else {
            savedArticles = []
            savedIDs = []
            return
        }

        savedArticles = Self.uniqueArticles(from: decoded)
        savedIDs = Set(savedArticles.map(\.id))
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(savedArticles) else { return }
        defaults.set(encoded, forKey: storageKey)
    }

    static func uniqueArticles(from articles: [Article]) -> [Article] {
        var seen = Set<String>()
        return articles.filter { seen.insert($0.id).inserted }
    }
}

@MainActor
@Observable
final class ReadHistoryStore {
    private(set) var recentlyRead: [Article] = []
    private(set) var readIDs: Set<String> = []

    private let defaults: UserDefaults
    private let storageKey: String
    private let maxItems = 50

    init(defaults: UserDefaults = .standard, storageKey: String = "recently_read_articles") {
        self.defaults = defaults
        self.storageKey = storageKey
        loadFromStorage()
    }

    func contains(_ article: Article) -> Bool {
        readIDs.contains(article.id)
    }

    func markRead(_ article: Article) {
        recentlyRead.removeAll(where: { $0.id == article.id })
        recentlyRead.insert(article, at: 0)
        readIDs.remove(article.id)
        readIDs.insert(article.id)

        if recentlyRead.count > maxItems {
            recentlyRead = Array(recentlyRead.prefix(maxItems))
            readIDs = Set(recentlyRead.map(\.id))
        }

        persist()
    }

    func clear() {
        recentlyRead = []
        readIDs = []
        persist()
    }

    private func loadFromStorage() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Article].self, from: data) else {
            recentlyRead = []
            readIDs = []
            return
        }

        recentlyRead = Array(SavedArticlesStore.uniqueArticles(from: decoded).prefix(maxItems))
        readIDs = Set(recentlyRead.map(\.id))
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(recentlyRead) else { return }
        defaults.set(encoded, forKey: storageKey)
    }
}
