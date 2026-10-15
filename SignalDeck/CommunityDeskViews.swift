import SwiftUI

struct TownDeskBriefingItem: Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let tags: [String]
    let updatedAt: Date
    let url: URL
}

struct LocalSignalItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let url: URL
    let category: String
}

enum CommunityDeskData {
    static let briefings: [TownDeskBriefingItem] = [
        .init(
            id: "budget-briefing",
            title: "Town Budget Watch",
            summary: "Track the latest votes, public hearings, and funding notes ahead of the next board session.",
            tags: ["Budget", "Town Board"],
            updatedAt: .now.addingTimeInterval(-3 * 60 * 60),
            url: AppLinks.requiredURL("https://riverheadlocal.com/")
        ),
        .init(
            id: "waterfront",
            title: "Waterfront Projects",
            summary: "Status updates on redevelopment phases, public input windows, and permitting timelines.",
            tags: ["Planning", "Infrastructure"],
            updatedAt: .now.addingTimeInterval(-8 * 60 * 60),
            url: AppLinks.requiredURL("https://riverheadlocal.com/")
        ),
        .init(
            id: "school-calendar",
            title: "School Calendar Pulse",
            summary: "Key district dates and upcoming board meeting checkpoints for the month.",
            tags: ["Schools", "Calendar"],
            updatedAt: .now.addingTimeInterval(-20 * 60 * 60),
            url: AppLinks.requiredURL("https://riverheadlocal.com/")
        )
    ]

    static let signals: [LocalSignalItem] = [
        .init(
            id: "town-clerk",
            title: "Town Clerk Public Notices",
            subtitle: "Permits, hearings, and legal notices.",
            url: AppLinks.requiredURL("https://riverheadlocal.com/"),
            category: "Notices"
        ),
        .init(
            id: "planning-board",
            title: "Planning Board Agendas",
            subtitle: "Upcoming agenda packets and meeting times.",
            url: AppLinks.requiredURL("https://riverheadlocal.com/"),
            category: "Agendas"
        ),
        .init(
            id: "public-safety",
            title: "Public Safety Alerts",
            subtitle: "Emergency updates and service bulletins.",
            url: AppLinks.requiredURL("https://riverheadlocal.com/"),
            category: "Alerts"
        )
    ]
}

struct TownDeskBriefingView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Town Desk Briefing")
                        .font(.title2.weight(.bold))
                    Text("Briefings built for public meetings, civic context, and follow-ups, starting with Riverhead.")
                        .font(BrandTheme.bodyFont())
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.cardFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                        .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
                )
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            ForEach(CommunityDeskData.briefings) { item in
                Button {
                    openURL(item.url)
                } label: {
                    TownDeskBriefingCard(item: item)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle("Town Desk")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

private struct TownDeskBriefingCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let item: TownDeskBriefingItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.title)
                .font(BrandTheme.headlineFont())
            Text(item.summary)
                .font(BrandTheme.bodyFont())
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(item.tags, id: \.self) { tag in
                    Text(tag.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                        .clipShape(Capsule())
                }

                Spacer()

                Text(item.updatedAt, style: .time)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandTheme.accentDark)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}

struct LocalSignalsView: View {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Local Signals")
                        .font(.title2.weight(.bold))
                    Text("Official civic sources and community alerts pulled straight from primary sources.")
                        .font(BrandTheme.bodyFont())
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BrandTheme.cardFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                        .stroke(BrandTheme.cardStroke(for: appSettings.effectiveHighContrast), lineWidth: 1)
                )
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            ForEach(CommunityDeskData.signals) { item in
                Button {
                    openURL(item.url)
                } label: {
                    LocalSignalCard(item: item)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
        .navigationTitle("Local Signals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

private struct LocalSignalCard: View {
    @Environment(AppSettingsStore.self) private var appSettings
    let item: LocalSignalItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrandTheme.accent)
                .frame(width: 36, height: 36)
                .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast))
                .clipShape(RoundedRectangle(cornerRadius: BrandTheme.iconCornerRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(BrandTheme.headlineFont())
                    .foregroundStyle(.primary)
                Text(item.subtitle)
                    .font(BrandTheme.bodyFont())
                    .foregroundStyle(.secondary)
                Text(item.category.uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(BrandTheme.accentDark)
            }

            Spacer()

            Image(systemName: "arrow.up.right.square")
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.cardCornerRadius, style: .continuous)
                .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
        )
    }
}
