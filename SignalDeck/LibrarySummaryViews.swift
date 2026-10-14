import SwiftUI

struct SavedDigestCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let articles: [Article]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Save-for-later digest")
                .font(BrandTheme.headlineFont())

            if articles.isEmpty {
                Text("Save headlines to build a local reading queue.")
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            } else {
                Text("You have \(articles.count) saved headline\(articles.count == 1 ? "" : "s") ready to open.")
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    digestMetric(title: "Newest", value: newestDateText)
                    digestMetric(title: "Sources", value: "\(uniqueSources.count)")
                    digestMetric(title: "Topics", value: "\(uniqueTopics.count)")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardFill(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }

    private var uniqueSources: Set<String> {
        Set(articles.map(\.sourceLabel))
    }

    private var uniqueTopics: Set<String> {
        Set(articles.compactMap(\.primaryTopic))
    }

    private var newestDateText: String {
        guard let newest = articles.map(\.publishedAt).max() else { return "None" }
        return newest.formatted(date: .abbreviated, time: .omitted)
    }

    private func digestMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(BrandTheme.accentDark)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
    }
}

struct RecentsSummaryCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let articles: [Article]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Session recap")
                .font(BrandTheme.headlineFont())

            if articles.isEmpty {
                Text("Recent reads will appear here once you open a headline.")
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            } else {
                Text("You opened \(articles.count) headline\(articles.count == 1 ? "" : "s") recently.")
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    digestMetric(title: "Top Source", value: topSource ?? "—")
                    digestMetric(title: "Top Topic", value: topTopic ?? "—")
                    digestMetric(title: "Latest", value: latestTimeText)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardFill(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }

    private var topSource: String? {
        let counts = Dictionary(grouping: articles, by: \.sourceLabel).mapValues { $0.count }
        return counts.max(by: { $0.value < $1.value })?.key
    }

    private var topTopic: String? {
        let topics = articles.compactMap(\.primaryTopic)
        let counts = Dictionary(grouping: topics, by: { $0 }).mapValues { $0.count }
        return counts.max(by: { $0.value < $1.value })?.key
    }

    private var latestTimeText: String {
        guard let latest = articles.map(\.publishedAt).max() else { return "—" }
        return latest.formatted(date: .omitted, time: .shortened)
    }

    private func digestMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(BrandTheme.accentDark)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
    }
}
