//
//  HomeBannerAdView.swift
//  SignalDeck
//
//  Fixed 320x50 banner for the Home and story detail screens.
//

import SwiftUI

#if canImport(GoogleMobileAds) && canImport(UIKit)
import GoogleMobileAds
import os.log
import UIKit

struct HomeBannerAdView: View {
    private var consent = AdConsentGate.shared
    private var removeAds = RemoveAdsStore.shared

    var body: some View {
        // No ad request before consent allows it, and none after Remove Ads.
        if consent.canRequestAds && !removeAds.isAdFree {
            BannerAdRepresentable(adUnitID: AdMobManager.bannerUnitID)
                // The standard banner is 320x50. Reserve that space up front so
                // the ad appears in place without the layout jumping.
                .frame(width: AdSizeBanner.size.width, height: AdSizeBanner.size.height)
                .frame(maxWidth: .infinity)
                // Ads are not article content, so VoiceOver skips them.
                .accessibilityHidden(true)
        }
    }
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let adUnitID: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        context.coordinator.bannerView = banner
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        if banner.adUnitID != adUnitID {
            banner.adUnitID = adUnitID
        }
        // Load once the banner is in the window. Later updates only load if
        // nothing has loaded or a load is not already in flight.
        context.coordinator.loadIfNeeded()
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        private let logger = Logger(subsystem: "Me.SignalDeck", category: "AdMobBanner")
        private var retryWorkItem: DispatchWorkItem?
        private var isLoaded = false
        private var isLoading = false

        weak var bannerView: BannerView?

        func loadIfNeeded() {
            guard !isLoaded, !isLoading else { return }
            loadAd()
        }

        func loadAd() {
            guard let bannerView else { return }
            retryWorkItem?.cancel()
            retryWorkItem = nil
            // Read the key window's root controller at load time. It can be
            // missing when the view is first created, and a load without it
            // fails silently, so wait for the window instead.
            guard let root = UIApplication.shared.topViewController else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.loadIfNeeded()
                }
                return
            }
            isLoading = true
            bannerView.rootViewController = root
            bannerView.load(Request())
            logger.debug("Banner load requested.")
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            isLoading = false
            isLoaded = true
            logger.info("Banner ad loaded successfully.")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            isLoading = false
            logger.error("Banner ad failed to load: \(error.localizedDescription)")
            scheduleRetry()
        }

        func bannerViewDidRecordImpression(_ bannerView: BannerView) {
            logger.info("Banner impression recorded.")
        }

        private func scheduleRetry() {
            retryWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.loadAd()
            }
            retryWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: work)
            logger.debug("Banner retry scheduled in 20 seconds.")
        }
    }
}

private extension UIApplication {
    var topViewController: UIViewController? {
        connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: \.isKeyWindow)?
            .rootViewController
    }
}
#else
struct HomeBannerAdView: View {
    var body: some View {
        EmptyView()
    }
}
#endif
