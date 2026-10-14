//
//  RegionTagger.swift
//  SignalDeck
//

import Foundation

enum RegionTagger {

    static func inferRegion(urlString: String?, title: String?, summary: String?, fallback: Region) -> Region {
        let host = (URL(string: urlString ?? "")?.host ?? "").lowercased()
        let blob = ((title ?? "") + " " + (summary ?? "")).lowercased()

        // Domain-first (most reliable)
        if host.contains("newsday.com") { return .longIsland }
        if host.contains("riverheadlocal") { return .longIsland }
        if host.contains("courant.com") { return .ct } // Hartford Courant
        if host.contains("ctcapitolreport") { return .ct }

        if containsAny(blob, ["suffolk county", "riverhead", "hauppauge", "long island", "l.i.", "li "]) { return .longIsland }
        if containsAny(blob, ["connecticut", "hartford", "new haven", "ct "]) { return .ct }
        if containsAny(blob, ["massachusetts", "boston", "beacon hill", "ma "]) { return .ma }

        if containsAny(blob, ["congress", "white house", "supreme court", "pentagon", "federal", "senate"]) {
            return .national
        }

        return fallback
    }

    private static func containsAny(_ text: String, _ needles: [String]) -> Bool {
        needles.contains(where: { n in !n.isEmpty && text.contains(n) })
    }
}
