//
//  AdMobManager.swift
//  SignalDeck
//
//  Google Mobile Ads configuration and startup.
//

import Foundation

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit

@MainActor
enum AdMobManager {
    static let appID = "ca-app-pub-9917450718827221~9192745419"
    static let productionBannerUnitID = "ca-app-pub-9917450718827221/9356396946"

    // The Coverage screen shares the Home unit until it has its own in AdMob.
    // Paste that unit's ID here to report on the two placements separately.
    static let productionCoverageBannerUnitID = productionBannerUnitID

    // Google-provided test ad units for development and QA: adaptive banner
    // for Home, fixed-size banner for Coverage.
    static let testBannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    static let testCoverageBannerUnitID = "ca-app-pub-3940256099942544/2934735716"

    static var bannerUnitID: String {
#if DEBUG
        testBannerUnitID
#else
        productionBannerUnitID
#endif
    }

    static var coverageBannerUnitID: String {
#if DEBUG
        testCoverageBannerUnitID
#else
        productionCoverageBannerUnitID
#endif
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
    static var bannerUnitID: String { "" }
    static var coverageBannerUnitID: String { "" }
    static func start() {}
    static func presentAdInspector() {}
}
#endif
