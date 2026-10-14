import SwiftUI

struct PublisherBadgeRow: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let hosts: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sources in this feed")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(hosts, id: \.self) { host in
                        Text(host)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                            .clipShape(Capsule())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct FeedHealthCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let lastUpdated: Date?
    let articles: [Article]
    let isLoading: Bool
    let allowedHosts: [String]
    let freshnessDelay: FreshnessDelayOption

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Feed health")
                    .font(BrandTheme.headlineFont())
                Spacer()
                if isLoading {
                    Label("Refreshing", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandTheme.accent)
                }
            }

            HStack(spacing: 12) {
                feedMetric(title: "Stories", value: "\(articles.count)")
                feedMetric(title: "Sources", value: "\(uniqueSources.count)")
                feedMetric(title: "Delay", value: freshnessDelay.title)
            }

            Text(lastUpdatedText)
                .font(.caption)
                .foregroundStyle(.secondary)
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
        Set(articles.map { $0.sourceLabel })
    }

    private var lastUpdatedText: String {
        guard let lastUpdated else {
            return "Waiting for the next feed refresh."
        }
        return "Last refreshed \(lastUpdated.formatted(date: .abbreviated, time: .shortened))."
    }

    private func feedMetric(title: String, value: String) -> some View {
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

struct WhyThisHereCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let tokens: [HeadlinesBrowseToken]
    let allowedHosts: [String]
    let blockedHosts: [String]
    let freshnessDelay: FreshnessDelayOption

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Why these headlines")
                .font(BrandTheme.headlineFont())

            if tokens.isEmpty {
                Text("Showing the latest headlines that match your allowed sources and freshness delay.")
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            } else {
                Text(tokens.map(\.label).joined(separator: " · "))
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                contextChip(label: "Allowed", value: "\(allowedHosts.count)")
                contextChip(label: "Blocked", value: "\(blockedHosts.count)")
                contextChip(label: "Delay", value: freshnessDelay.title)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.chromeFill(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }

    private func contextChip(label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Text(label.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandTheme.accentDark)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
        .clipShape(Capsule())
    }
}
