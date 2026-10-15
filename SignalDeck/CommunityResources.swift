// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation

struct CommunityResourceSection: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let items: [CommunityResource]
}

struct CommunityResource: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let url: URL
}

extension CommunityResourceSection {
    static let all: [CommunityResourceSection] = [
        .init(
            id: "events",
            title: L10n.tr("Events"),
            subtitle: L10n.tr("Calendar and happenings around Riverhead"),
            items: [
                .init(
                    id: "town-agendas",
                    title: L10n.tr("Town Meetings and Agendas"),
                    subtitle: L10n.tr("Official Riverhead meeting schedules, agendas, and minutes."),
                    icon: "building.columns",
                    url: AppLinks.requiredURL("https://riverheadny.iqm2.com/Citizens/default.aspx")
                ),
                .init(
                    id: "library-events",
                    title: L10n.tr("Riverhead Free Library Events"),
                    subtitle: L10n.tr("Programs, talks, and community events from the library."),
                    icon: "books.vertical",
                    url: AppLinks.requiredURL("https://www.riverheadlibrary.org/events/")
                ),
                .init(
                    id: "newsletter",
                    title: L10n.tr("Riverhead Local Newsletter"),
                    subtitle: L10n.tr("Get local headlines and updates by email."),
                    icon: "newspaper",
                    url: AppLinks.requiredURL("https://riverheadlocal.com/newsletters/")
                )
            ]
        ),
    ]
}
