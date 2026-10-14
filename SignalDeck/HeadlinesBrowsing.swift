import Foundation

struct HeadlinesBrowsePreferences: Codable {
    var query: String = ""
    var filterRawValue: String = HeadlinesFilter.all.rawValue
    var selectedTopic: String?
    var sortOrderRawValue: String = HeadlinesSortOrder.newest.rawValue

    private static let storageKey = "headlines_browse_preferences"

    var filter: HeadlinesFilter {
        get { HeadlinesFilter(rawValue: filterRawValue) ?? .all }
        set { filterRawValue = newValue.rawValue }
    }

    var sortOrder: HeadlinesSortOrder {
        get { HeadlinesSortOrder(rawValue: sortOrderRawValue) ?? .newest }
        set { sortOrderRawValue = newValue.rawValue }
    }

    var hasActiveFilters: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        filter != .all ||
        selectedTopic != nil ||
        sortOrder != .newest
    }

    static func load(defaults: UserDefaults = .standard) -> HeadlinesBrowsePreferences {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(HeadlinesBrowsePreferences.self, from: data) else {
            return HeadlinesBrowsePreferences()
        }

        return decoded
    }

    func persist(defaults: UserDefaults = .standard) {
        guard let encoded = try? JSONEncoder().encode(self) else { return }
        defaults.set(encoded, forKey: Self.storageKey)
    }
}

enum HeadlinesBrowseToken: Identifiable, Hashable {
    case filter(HeadlinesFilter)
    case topic(String)
    case sort(HeadlinesSortOrder)
    case query(String)

    var id: String {
        switch self {
        case .filter(let filter):
            "filter-\(filter.rawValue)"
        case .topic(let topic):
            "topic-\(topic)"
        case .sort(let order):
            "sort-\(order.rawValue)"
        case .query(let query):
            "query-\(query)"
        }
    }

    var label: String {
        switch self {
        case .filter(let filter):
            "Showing: \(filter.localizedTitle)"
        case .topic(let topic):
            "Topic: \(topic)"
        case .sort(let order):
            "Sort: \(order.localizedTitle)"
        case .query(let query):
            "Search: \(query)"
        }
    }
}
