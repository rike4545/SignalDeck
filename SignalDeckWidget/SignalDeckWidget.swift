import Foundation
import SwiftUI
import WidgetKit

private struct SharedArticle: Codable {
    let id: String
    let title: String
    let url: URL
    let publishedAt: Date
    let summary: String
    let topics: [String]
}

private struct SharedCachedPayload: Codable {
    let articles: [SharedArticle]
    let lastUpdated: Date?
}

private struct WidgetHeadline: Identifiable {
    let id: String
    let title: String
    let url: URL
    let publishedAt: Date
    let topic: String?
    let isBreaking: Bool
}

private struct HeadlinesWidgetEntry: TimelineEntry {
    let date: Date
    let headlines: [WidgetHeadline]
    let statusText: String
    let showsBreakingBadge: Bool
}

private enum WidgetHeadlineMode: String {
    case topHeadlines
    case breakingOnly
}

private enum WidgetLinks {
    static let feedSources: [URL] = [
        URL(string: "https://riverheadlocal.com/feed/")!,
        URL(string: "https://suffolktimes.timesreview.com/feed/")!,
        URL(string: "https://northforksun.com/feed/")!
    ]
    static let appGroupIdentifier = "group.Me.SignalDeck.shared"
    static let cacheKey = "cached_headlines"
    static let breakingArticleIDKey = "widget_breaking_article_id"
    static let breakingArticleDateKey = "widget_breaking_article_date"
    static let widgetHeadlineModeKey = "app_widget_headline_mode"

    static func articleURL(for articleURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = "signaldeck"
        components.host = "article"
        components.queryItems = [URLQueryItem(name: "url", value: articleURL.absoluteString)]
        return components.url ?? articleURL
    }

    static let headlinesURL = URL(string: "signaldeck://headlines")!
}

private struct HeadlinesWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeadlinesWidgetEntry {
        HeadlinesWidgetEntry(date: .now, headlines: Self.placeholderHeadlines, statusText: "Top headlines", showsBreakingBadge: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeadlinesWidgetEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }

        Task {
            completion(await loadEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeadlinesWidgetEntry>) -> Void) {
        Task {
            let entry = await loadEntry()
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }

    private func loadEntry() async -> HeadlinesWidgetEntry {
        let mode = widgetHeadlineMode()
        let headlines = await fetchHeadlines()
        let breakingHeadlinePresent = headlines.contains(where: \.isBreaking)
        let statusText: String
        if headlines.isEmpty {
            statusText = mode == .breakingOnly ? "No breaking right now" : "Open app for latest update"
        } else {
            statusText = breakingHeadlinePresent ? "Breaking news" : "Top headlines"
        }

        return HeadlinesWidgetEntry(
            date: .now,
            headlines: headlines.isEmpty ? Self.placeholderHeadlines : headlines,
            statusText: statusText,
            showsBreakingBadge: breakingHeadlinePresent
        )
    }

    private func fetchHeadlines() async -> [WidgetHeadline] {
        let mode = widgetHeadlineMode()
        let cached = loadHeadlinesFromSharedCache()
        if !cached.isEmpty {
            return applyWidgetMode(cached, mode: mode)
        }

        let fetched = await fetchHeadlinesFromFeeds()
        return applyWidgetMode(fetched, mode: mode)
    }

    private func loadHeadlinesFromSharedCache() -> [WidgetHeadline] {
        guard let defaults = UserDefaults(suiteName: WidgetLinks.appGroupIdentifier),
              let data = defaults.data(forKey: WidgetLinks.cacheKey),
              let payload = try? JSONDecoder().decode(SharedCachedPayload.self, from: data) else {
            return []
        }

        let breakingArticleID = defaults.string(forKey: WidgetLinks.breakingArticleIDKey)
        let breakingArticleDate = defaults.object(forKey: WidgetLinks.breakingArticleDateKey) as? Date
        let hasActiveBreakingWindow: Bool
        if let breakingArticleDate {
            hasActiveBreakingWindow = Date().timeIntervalSince(breakingArticleDate) <= 6 * 60 * 60
        } else {
            hasActiveBreakingWindow = false
        }

        return payload.articles
            .sorted { lhs, rhs in
                let lhsIsBreaking = hasActiveBreakingWindow && lhs.id == breakingArticleID
                let rhsIsBreaking = hasActiveBreakingWindow && rhs.id == breakingArticleID
                if lhsIsBreaking != rhsIsBreaking {
                    return lhsIsBreaking
                }
                return lhs.publishedAt > rhs.publishedAt
            }
            .prefix(4)
            .map {
                WidgetHeadline(
                    id: $0.id,
                    title: $0.title,
                    url: $0.url,
                    publishedAt: $0.publishedAt,
                    topic: $0.topics.first,
                    isBreaking: hasActiveBreakingWindow && $0.id == breakingArticleID
                )
            }
    }

    private func widgetHeadlineMode() -> WidgetHeadlineMode {
        guard let defaults = UserDefaults(suiteName: WidgetLinks.appGroupIdentifier) else {
            return .topHeadlines
        }
        return WidgetHeadlineMode(rawValue: defaults.string(forKey: WidgetLinks.widgetHeadlineModeKey) ?? "") ?? .topHeadlines
    }

    private func applyWidgetMode(_ headlines: [WidgetHeadline], mode: WidgetHeadlineMode) -> [WidgetHeadline] {
        switch mode {
        case .topHeadlines:
            return headlines
        case .breakingOnly:
            return headlines.filter { $0.isBreaking }
        }
    }

    private func fetchHeadlinesFromFeeds() async -> [WidgetHeadline] {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 40
        configuration.httpAdditionalHeaders = [
            "User-Agent": "SignalDeckWidget/1.0 (iPhone; iOS)"
        ]
        let session = URLSession(configuration: configuration)

        var parsedItems: [WidgetRSSFeedParser.ParsedItem] = []

        await withTaskGroup(of: [WidgetRSSFeedParser.ParsedItem].self) { group in
            for feedURL in WidgetLinks.feedSources {
                group.addTask {
                    do {
                        let (data, response) = try await session.data(from: feedURL)
                        guard let http = response as? HTTPURLResponse,
                              (200...299).contains(http.statusCode) else {
                            return []
                        }
                        return WidgetRSSFeedParser.parse(data: data)
                    } catch {
                        return []
                    }
                }
            }

            for await items in group {
                parsedItems.append(contentsOf: items)
            }
        }

        return parsedItems
            .sorted { $0.publishedAt > $1.publishedAt }
            .uniquedByURL()
            .prefix(4)
            .map {
                WidgetHeadline(
                    id: $0.url.absoluteString,
                    title: $0.title,
                    url: $0.url,
                    publishedAt: $0.publishedAt,
                    topic: $0.topics.first,
                    isBreaking: false
                )
            }
    }

    private static let placeholderHeadlines: [WidgetHeadline] = [
        WidgetHeadline(
            id: "preview-1",
            title: "Riverhead Town Board reviews next phase of waterfront improvements",
            url: URL(string: "https://riverheadlocal.com/")!,
            publishedAt: .now,
            topic: "Town Board",
            isBreaking: false
        ),
        WidgetHeadline(
            id: "preview-2",
            title: "Weekend weather watch posted for the North Fork",
            url: URL(string: "https://riverheadlocal.com/")!,
            publishedAt: .now.addingTimeInterval(-3600),
            topic: "Weather",
            isBreaking: false
        ),
        WidgetHeadline(
            id: "preview-3",
            title: "School district outlines spring budget timeline",
            url: URL(string: "https://riverheadlocal.com/")!,
            publishedAt: .now.addingTimeInterval(-7200),
            topic: "Schools",
            isBreaking: false
        )
    ]
}

private extension Array where Element == WidgetRSSFeedParser.ParsedItem {
    func uniquedByURL() -> [Element] {
        var seen = Set<String>()
        return filter { item in
            seen.insert(item.url.absoluteString).inserted
        }
    }
}

private enum WidgetRSSFeedParser {
    typealias ParsedItem = (title: String, url: URL, publishedAt: Date, topics: [String])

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
        private var currentCategory = ""
        private var currentCategories: [String] = []
        private var insideItem = false

        private lazy var dateFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "E, d MMM yyyy HH:mm:ss Z"
            return formatter
        }()

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String : String] = [:]
        ) {
            currentElement = elementName.lowercased()

            if currentElement == "item" {
                insideItem = true
                currentTitle = ""
                currentLink = ""
                currentPubDate = ""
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
            case "category":
                currentCategory += string
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            if insideItem, elementName.lowercased() == "category" {
                let category = Self.clean(currentCategory)
                if !category.isEmpty, !currentCategories.contains(category) {
                    currentCategories.append(category)
                }
                currentCategory = ""
            }

            if elementName.lowercased() == "item" {
                insideItem = false

                let title = Self.clean(currentTitle)
                let link = Self.clean(currentLink)

                guard !title.isEmpty, let url = URL(string: link) else { return }

                let publishedAt = dateFormatter.date(from: Self.clean(currentPubDate)) ?? .distantPast
                items.append((title: title, url: url, publishedAt: publishedAt, topics: currentCategories))
            }
        }

        private static func clean(_ text: String) -> String {
            text
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

private struct SignalDeckWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HeadlinesWidgetEntry

    private var accentColor: Color {
        Color(red: 0.72, green: 0.10, blue: 0.13)
    }

    private var accentSoft: Color {
        Color(red: 0.94, green: 0.80, blue: 0.78)
    }

    private var widgetPadding: CGFloat {
        switch family {
        case .systemSmall:
            return 12
        case .systemMedium:
            return 14
        default:
            return 16
        }
    }

    private var updatedText: String {
        entry.date.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        switch family {
        case .systemSmall:
            smallWidget
        case .systemMedium:
            mediumWidget
        default:
            largeWidget
        }
    }

    private var smallWidget: some View {
        let lead = entry.headlines.first

        return VStack(alignment: .leading, spacing: 10) {
            widgetHeader
            Spacer(minLength: 0)

            if let lead {
                Text(lead.title)
                    .font(.headline.weight(.semibold))
                    .lineLimit(3)
                widgetFooter(for: lead)
            }
        }
        .padding(widgetPadding)
        .padding(.top, 2)
        .widgetURL(lead.map { WidgetLinks.articleURL(for: $0.url) } ?? WidgetLinks.headlinesURL)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    private var mediumWidget: some View {
        VStack(alignment: .leading, spacing: 10) {
            widgetHeader

            ForEach(Array(entry.headlines.prefix(2).enumerated()), id: \.element.id) { index, headline in
                Link(destination: WidgetLinks.articleURL(for: headline.url)) {
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(headline.isBreaking ? Color.red : accentColor.opacity(0.4))
                            .frame(width: 3)
                            .padding(.top, 6)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(headline.title)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                            widgetFooter(for: headline)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 1)

                if index < min(entry.headlines.count, 2) - 1 {
                    Divider().opacity(0.3)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(widgetPadding)
        .padding(.top, 4)
        .widgetURL(WidgetLinks.headlinesURL)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    private var largeWidget: some View {
        VStack(alignment: .leading, spacing: 14) {
            widgetHeader

            ForEach(Array(entry.headlines.prefix(4).enumerated()), id: \.element.id) { index, headline in
                Link(destination: WidgetLinks.articleURL(for: headline.url)) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(headline.isBreaking ? "BREAKING" : (index == 0 ? "LEAD" : "TOP \(index + 1)"))
                                .font(.caption2.weight(.black))
                                .foregroundStyle(headline.isBreaking ? .red : .red)
                            if let topic = headline.topic, !topic.isEmpty {
                                Text(topic.uppercased())
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text(headline.title)
                            .font(index == 0 ? .headline.weight(.bold) : .subheadline.weight(.semibold))
                            .lineLimit(index == 0 ? 3 : 2)
                            .multilineTextAlignment(.leading)

                        widgetFooter(for: headline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)

                if index < min(entry.headlines.count, 4) - 1 {
                    Divider().opacity(0.35)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(widgetPadding)
        .padding(.top, 2)
        .widgetURL(WidgetLinks.headlinesURL)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    private var widgetHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [accentColor, accentSoft, accentColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 3)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SIGNALDECK")
                        .font(.caption2.weight(.black))
                        .tracking(1.2)
                        .foregroundStyle(accentColor)
                    HStack(spacing: 6) {
                        Text(entry.statusText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(updatedText)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if entry.showsBreakingBadge {
                    Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption2.weight(.black))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.red.opacity(0.16))
                        .foregroundStyle(.red)
                        .clipShape(Capsule())
                } else {
                    Image(systemName: "newspaper.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(accentColor)
                }
            }
        }
        .padding(.top, 6)
        .padding(.trailing, 4)
    }

    private func widgetFooter(for headline: WidgetHeadline) -> some View {
        HStack(spacing: 8) {
            if let topic = headline.topic, !topic.isEmpty {
                Text(topic.uppercased())
                    .lineLimit(1)
            }
            Text(headline.publishedAt, style: .time)
                .lineLimit(1)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.secondary)
    }

    private var widgetBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.99, green: 0.97, blue: 0.95),
                    Color.white
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [accentSoft.opacity(0.35), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 160
            )
        }
    }
}

struct SignalDeckWidget: Widget {
    let kind = "SignalDeckWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HeadlinesWidgetProvider()) { entry in
            SignalDeckWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("SignalDeck")
        .description("See SignalDeck headlines and town-desk updates from your Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct SignalDeckWidgetBundle: WidgetBundle {
    var body: some Widget {
        SignalDeckWidget()
    }
}
