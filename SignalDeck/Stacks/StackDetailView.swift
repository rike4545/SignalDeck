import SwiftUI
import Observation
import SwiftData

struct StackDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(AppExperienceStore.self) private var appExperience
    @EnvironmentObject private var store: StacksStore
    let stack: StoryStack

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    SourceDots(names: stack.uniqueSources, maxVisible: 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(stack.items.count) stories from \(stack.uniqueSources.count) sources")
                            .font(BrandTheme.headlineFont())
                        Text(stack.uniqueSources.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .listRowBackground(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
            }

            Section {
                ForEach(sortedItems) { h in
                    NavigationLink {
                        ReaderView(headline: h)
                    } label: {
                        row(for: h)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button { toggleSaved(h) } label: {
                            Label(h.isSaved ? "Unsave" : "Save", systemImage: h.isSaved ? "bookmark.slash" : "bookmark")
                        }
                        .tint(.blue)

                        Button { toggleRead(h) } label: {
                            Label(h.isRead ? "Mark unread" : "Mark read", systemImage: h.isRead ? "circle" : "checkmark.circle")
                        }
                        .tint(.gray)
                    }
                    .listRowBackground(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                    // Same actions for VoiceOver / Switch Control users.
                    .accessibilityAction(named: h.isSaved ? "Unsave" : "Save") { toggleSaved(h) }
                    .accessibilityAction(named: h.isRead ? "Mark unread" : "Mark read") { toggleRead(h) }
                }
            } header: {
                Text("Coverage")
                    .accessibilityAddTraits(.isHeader)
            }

            // Sponsored area, clearly separated and labeled, after the coverage list (AdMob LocalAD134).
            if appExperience.canShowAds {
                Section {
                    HeadlinesBannerCard()
                        .listRowInsets(.init(top: 14, leading: 14, bottom: 14, trailing: 14))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.insetGrouped)
        .stacksScreenBackground(highContrast: appSettings.effectiveHighContrast)
        .navigationTitle("Coverage")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(for h: Headline) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(h.sourceName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if h.isSaved { StatusBadge(text: "Saved", systemImage: "bookmark.fill") }
                if !h.isRead { StatusBadge(text: "Unread", systemImage: "circle.fill", tint: BrandTheme.accent) }
            }
            Text(h.title)
                .font(.body.weight(.semibold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the publisher's page")
    }

    private func toggleSaved(_ h: Headline) {
        h.isSaved.toggle()
        try? modelContext.save()
        A11y.announce(h.isSaved ? String(localized: "Saved") : String(localized: "Removed from saved"))
    }

    private func toggleRead(_ h: Headline) {
        h.isRead.toggle()
        try? modelContext.save()
        A11y.announce(h.isRead ? String(localized: "Marked read") : String(localized: "Marked unread"))
    }

    private var sortedItems: [Headline] {
        stack.items.sorted { store.score($0) > store.score($1) }
    }
}
