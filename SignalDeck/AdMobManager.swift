//
//  AdMobManager.swift
//  SignalDeck
//
//  Google Mobile Ads configuration and startup.
//

import Foundation

/// The places SignalDeck shows a banner. Each has its own ad unit setting so
/// AdMob can report on them separately.
nonisolated enum BannerPlacement: CaseIterable, Sendable {
    case home
    case storyDetail
}

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit

@MainActor
enum AdMobManager {
    static let appID = "ca-app-pub-9917450718827221~9192745419"
    static let productionHomeBannerUnitID = "ca-app-pub-9917450718827221/9356396946"
    // Shares the Home unit until a separate banner unit is created in AdMob.
    // Replace this ID with the new unit to compare the two placements.
    static let productionStoryBannerUnitID = productionHomeBannerUnitID

    // Google-provided test ad units for development and QA: one for adaptive
    // banners, one for fixed sizes.
    static let testAdaptiveBannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    static let testFixedBannerUnitID = "ca-app-pub-3940256099942544/2934735716"

    static func bannerUnitID(for placement: BannerPlacement) -> String {
#if DEBUG
        switch placement {
        case .home: testAdaptiveBannerUnitID
        case .storyDetail: testFixedBannerUnitID
        }
#else
        productionBannerUnitID(for: placement)
#endif
    }

    static func productionBannerUnitID(for placement: BannerPlacement) -> String {
        switch placement {
        case .home: productionHomeBannerUnitID
        case .storyDetail: productionStoryBannerUnitID
        }
    }

    /// Seconds to wait before asking again when no ad has loaded yet: 30, 60,
    /// 120, 240, then every 5 minutes.
    static func bannerRetryDelay(afterFailures failures: Int) -> TimeInterval {
        let doublings = min(max(failures - 1, 0), 4)
        return min(30 * pow(2, Double(doublings)), 300)
    }

    static func start() {
        MobileAds.shared.start(completionHandler: nil)
    }

    static func presentAdInspector() {
        MobileAds.shared.presentAdInspector(from: nil) { error in
            if let error {
                NSLog("AdMob Ad Inspector failed: \(error.localizedDescription)")
            }
        }
    }
}
#else
@MainActor
enum AdMobManager {
    static let appID = "ca-app-pub-9917450718827221~9192745419"
    static func bannerUnitID(for placement: BannerPlacement) -> String { "" }
    static func start() {}
    static func presentAdInspector() {}
}
#endif
