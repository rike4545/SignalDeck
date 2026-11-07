//
//  AdMobManager.swift
//  SignalDeck
//
//  Google Mobile Ads configuration. Debug builds use Google's test inventory.
//

import Foundation

#if canImport(GoogleMobileAds)
import GoogleMobileAds
import UIKit

@MainActor
enum AdMobManager {
    static let appID = "ca-app-pub-9917450718827221~9192745419"
    static let productionNativeUnitID = "ca-app-pub-9917450718827221/7405500577"
    static let testNativeUnitID = "ca-app-pub-3940256099942544/3986624511"

    static var nativeAdUnitID: String {
#if DEBUG
        testNativeUnitID
#else
        productionNativeUnitID
#endif
    }

    static func start(completion: @escaping @MainActor @Sendable () -> Void) {
        Task { @MainActor in
            _ = await MobileAds.shared.start()
            completion()
        }
    }

#if DEBUG
    /// Development-only diagnostics. This API is not compiled into Release builds.
    static func presentAdInspector() {
        MobileAds.shared.presentAdInspector(from: nil) { error in
            if let error {
                NSLog("AdMob Ad Inspector failed: \(error.localizedDescription)")
            }
        }
    }
#endif
}
#else
@MainActor
enum AdMobManager {
    static let appID = "ca-app-pub-9917450718827221~9192745419"
    static var nativeAdUnitID: String { "" }
    static func start() {}
    static func presentAdInspector() {}
}
#endif
