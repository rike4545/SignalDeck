import SwiftUI
import SwiftData

struct StackDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: SignalDeckStore
    let stack: StoryStack

    var body: some View {
        List {
            Section("Coverage") {
                ForEach(sortedItems) { h in
                    NavigationLink {
                        ReaderView(headline: h)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(h.sourceName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if h.isSaved { Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(.secondary) }
                                if !h.isRead { Image(systemName: "circle.fill").font(.caption2).foregroundStyle(.secondary) }
                            }
                            Text(h.title)
                                .font(.body.weight(.semibold))
                                .lineLimit(3)
                            if let s = h.summary, !s.isEmpty {
                                Text(s).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(ArticleAccessibility.label(
                            title: h.title,
                            source: h.sourceName,
                            date: h.publishedAt ?? h.fetchedAt,
                            summary: h.summary
                        ))
                        .accessibilityValue(ArticleAccessibility.state(isRead: h.isRead, isSaved: h.isSaved))
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button {
                            h.isSaved.toggle()
                            try? modelContext.save()
                        } label: {
                            Label(h.isSaved ? "Unsave" : "Save", systemImage: h.isSaved ? "bookmark.slash" : "bookmark")
                        }
                        .tint(.blue)

                        Button {
                            h.isRead.toggle()
                            try? modelContext.save()
                        } label: {
                            Label(h.isRead ? "Unread" : "Read", systemImage: h.isRead ? "circle" : "checkmark.circle")
                        }
                        .tint(.gray)
                    }
                }
            }

            Section {
                HomeBannerAdView()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .listRowInsets(.init(top: 20, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .navigationTitle("Coverage")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sortedItems: [Headline] {
        stack.items.sorted { store.score($0) > store.score($1) }
    }
}
