//
//  StackEngine.swift
//  SignalDeck
//
//  Next-wave clustering:
//  - Primary clustering by canonical URL key (removes utm/fbclid/etc)
//  - Fallback clustering by normalized title fingerprint
//
//  Swift 6 • iOS 17+
//

import Foundation

struct StoryStack: Identifiable, Hashable {
    private static let rtf: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    let id: String
    let items: [Headline]
    let top: Headline
    let newest: Date
    let uniqueSources: [String]
    let region: Region
    let reasonTag: String?

    var regionLabel: String { region.displayName }

    var previewItems: [Headline] {
        let rest = items.filter { $0.id != top.id }
        return Array(rest.prefix(3))
    }

    var relativeTime: String {
        Self.rtf.localizedString(for: newest, relativeTo: Date())
    }

    static func == (lhs: StoryStack, rhs: StoryStack) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum StackEngine {

    static func buildStacks(from headlines: [Headline], score: (Headline) -> Double) -> [StoryStack] {
        guard !headlines.isEmpty else { return [] }

        var buckets: [String: [Headline]] = [:]
        buckets.reserveCapacity(min(400, headlines.count))

        for h in headlines {
            let urlKey = URLTools.canonicalKey(h.url)
            let key: String
            if let urlKey, !urlKey.isEmpty {
                key = "u|\(urlKey)"
            } else {
                let day = dayBucket(h.publishedAt ?? h.fetchedAt)
                let fp = fingerprint(h.title)
                key = "t|\(day)|\(fp)"
            }
            buckets[key, default: []].append(h)
        }

        var stacks: [StoryStack] = []
        stacks.reserveCapacity(buckets.count)

        for (key, items) in buckets {
            guard let top = items.max(by: { score($0) < score($1) }) else { continue }

            let newest = items
                .map { $0.publishedAt ?? $0.fetchedAt }
                .max() ?? (top.publishedAt ?? top.fetchedAt)

            let sources = Array(Set(items.map { $0.sourceName })).sorted()
            let region = chooseRegion(for: items, fallback: top.sourceRegion)
            let reason = makeReasonTag(itemsCount: items.count, sourcesCount: sources.count, region: region)

            let sortedItems = items.sorted { a, b in
                let da = a.publishedAt ?? a.fetchedAt
                let db = b.publishedAt ?? b.fetchedAt
                if da != db { return da > db }
                return a.title.count > b.title.count
            }

            stacks.append(
                StoryStack(
                    id: key,
                    items: sortedItems,
                    top: top,
                    newest: newest,
                    uniqueSources: sources,
                    region: region,
                    reasonTag: reason
                )
            )
        }

        stacks.sort { a, b in
            if a.newest != b.newest { return a.newest > b.newest }
            return score(a.top) > score(b.top)
        }

        return stacks
    }

    private static func dayBucket(_ date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return "\(comps.year ?? 0)-\(comps.month ?? 0)-\(comps.day ?? 0)"
    }

    private static func fingerprint(_ title: String) -> String {
        let lowered = title.lowercased()
        let stripped = lowered
            .replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let stop: Set<String> = ["a","an","the","and","or","to","of","in","on","for","with","at","by"]
        let parts = stripped.split(separator: " ").map(String.init).filter { !stop.contains($0) }

        return parts.prefix(14).joined(separator: "_")
    }

    private static func chooseRegion(for items: [Headline], fallback: Region) -> Region {
        let regions = items.map { $0.sourceRegion }
        if regions.contains(.longIsland) { return .longIsland }
        if regions.contains(where: { $0.isNewEngland }) { return regions.first(where: { $0.isNewEngland }) ?? fallback }
        if regions.contains(.national) { return .national }
        return fallback
    }

    private static func makeReasonTag(itemsCount: Int, sourcesCount: Int, region: Region) -> String? {
        var parts: [String] = []
        if sourcesCount >= 2 { parts.append("\(sourcesCount) sources") }
        if itemsCount >= 3 { parts.append("\(itemsCount) hits") }
        if region == .national { parts.append("national") }
        if parts.isEmpty { return nil }
        return parts.joined(separator: " • ")
    }
}
