import Foundation
import Testing
@testable import SignalDeck

/// Guards the ad setup: debug and test builds must only ever request Google's
/// sample units (live impressions from development break AdMob policy), live
/// units must belong to this publisher account, and the app ID in Info.plist
/// must match the one the code starts the SDK with.
@MainActor
struct AdPlacementConfigTests {
    private let googleTestUnit = "ca-app-pub-3940256099942544/"
    private let publisherUnit = "ca-app-pub-9917450718827221/"
    private let publisherApp = "ca-app-pub-9917450718827221~"

    private func infoPlistAppID() -> String? {
        Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String
    }

    @Test(arguments: BannerPlacement.allCases)
    func debugBuildsUseGoogleTestBanner(placement: BannerPlacement) {
        #expect(AdMobManager.bannerUnitID(for: placement).hasPrefix(googleTestUnit))
    }

    @Test(arguments: BannerPlacement.allCases)
    func liveBannerBelongsToPublisher(placement: BannerPlacement) {
        #expect(AdMobManager.productionBannerUnitID(for: placement).hasPrefix(publisherUnit))
    }

    @Test func bannerRetriesBackOffToFiveMinutes() {
        let delays = (1...6).map { AdMobManager.bannerRetryDelay(afterFailures: $0) }
        #expect(delays == [30, 60, 120, 240, 300, 300])
    }

    @Test func infoPlistAppIDMatchesCode() {
        #expect(AdMobManager.appID.hasPrefix(publisherApp))
        #expect(infoPlistAppID() == AdMobManager.appID)
    }
}
