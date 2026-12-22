//
//  HomeBannerAdView.swift
//  SignalDeck
//
//  Banner ads for the Home and story detail screens.
//
//  Home uses a large anchored adaptive banner, which is 50 to 150 points tall
//  depending on the device. Story detail uses a 300x250 medium rectangle at the
//  end of its list.
//

import SwiftUI

#if canImport(GoogleMobileAds) && canImport(UIKit)
import GoogleMobileAds
import os.log
import UIKit

/// The bar above the tab bar on Home. Takes no space at all when there is no
/// ad to show: before consent, after Remove Ads, or when no ad could load.
struct HomeBannerAdView: View {
    private var consent = AdConsentGate.shared
    private var removeAds = RemoveAdsStore.shared

    @State private var width: CGFloat = 0

    var body: some View {
        if consent.canRequestAds && !removeAds.isAdFree {
            VStack(spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 0)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width.rounded(.down)
                    } action: { newWidth in
                        width = newWidth
                    }

                if width > 0 {
                    BannerSlot(
                        adUnitID: AdMobManager.bannerUnitID(for: .home),
                        adSize: largeAnchoredAdaptiveBanner(width: width)
                    ) { banner in
                        VStack(spacing: 0) {
                            Divider()
                            // The gap below keeps the ad clear of the tab bar,
                            // so nobody opens it by accident.
                            banner.padding(.vertical, 8)
                        }
                        .background(.thinMaterial)
                    }
                    // An adaptive ad only fits the width it was requested for,
                    // so rotation starts over with a new banner.
                    .id(width)
                }
            }
        }
    }
}

/// The last section of the story detail list.
struct StoryBannerAdSection: View {
    private var consent = AdConsentGate.shared
    private var removeAds = RemoveAdsStore.shared

    var body: some View {
        if consent.canRequestAds && !removeAds.isAdFree {
            Section {
                BannerSlot(
                    adUnitID: AdMobManager.bannerUnitID(for: .storyDetail),
                    adSize: AdSizeMediumRectangle
                ) { banner in
                    banner
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .listRowInsets(.init(top: 20, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
    }
}

/// One banner with its surrounding decoration. The space is reserved while the
/// ad loads so the layout does not jump under someone's finger, and collapses
/// if no ad could be loaded. The banner itself stays alive for later retries.
private struct BannerSlot<Decorated: View>: View {
    let adUnitID: String
    let adSize: AdSize
    @ViewBuilder let decorate: (AnyView) -> Decorated

    @State private var isCollapsed = false

    var body: some View {
        decorate(AnyView(
            BannerAdRepresentable(
                adUnitID: adUnitID,
                adSize: adSize,
                isCollapsed: $isCollapsed
            )
            .frame(width: adSize.size.width, height: adSize.size.height)
            // Ads are not article content, so VoiceOver skips them.
            .accessibilityHidden(true)
        ))
        .frame(height: isCollapsed ? 0 : nil, alignment: .top)
        .clipped()
        .allowsHitTesting(!isCollapsed)
    }
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let adUnitID: String
    let adSize: AdSize
    @Binding var isCollapsed: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isCollapsed: $isCollapsed)
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        context.coordinator.bannerView = banner
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        // Load once the banner is in the window. Later updates only load if
        // nothing has loaded and no load or retry is pending.
        context.coordinator.loadIfNeeded()
    }

    static func dismantleUIView(_ banner: BannerView, coordinator: Coordinator) {
        coordinator.cancelRetry()
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        private let logger = Logger(subsystem: "Me.SignalDeck", category: "AdMobBanner")
        private let isCollapsed: Binding<Bool>
        private var retryWorkItem: DispatchWorkItem?
        private var failedAttempts = 0
        private var isLoaded = false
        private var isLoading = false

        weak var bannerView: BannerView?

        init(isCollapsed: Binding<Bool>) {
            self.isCollapsed = isCollapsed
        }

        func loadIfNeeded() {
            guard !isLoaded, !isLoading, retryWorkItem == nil else { return }
            loadAd()
        }

        func cancelRetry() {
            retryWorkItem?.cancel()
            retryWorkItem = nil
        }

        private func loadAd() {
            guard let bannerView else { return }
            // Read the key window's root controller at load time. It can be
            // missing when the view is first created, and a load without it
            // fails silently, so wait for the window instead.
            guard let root = UIApplication.shared.topViewController else {
                scheduleLoad(after: 0.5)
                return
            }
            isLoading = true
            bannerView.rootViewController = root
            bannerView.load(Request())
            logger.debug("Banner load requested.")
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            cancelRetry()
            isLoading = false
            isLoaded = true
            failedAttempts = 0
            isCollapsed.wrappedValue = false
            let network = bannerView.responseInfo?.loadedAdNetworkResponseInfo?.adNetworkClassName ?? "unknown"
            logger.info("Banner ad loaded from \(network, privacy: .public).")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            isLoading = false
            logger.error("Banner ad failed to load: \(error.localizedDescription)")
            // After a first ad, the SDK refreshes on the schedule set in AdMob
            // and keeps the current ad when a refresh fails.
            guard !isLoaded else { return }
            isCollapsed.wrappedValue = true
            failedAttempts += 1
            scheduleLoad(after: AdMobManager.bannerRetryDelay(afterFailures: failedAttempts))
        }

        func bannerViewDidRecordImpression(_ bannerView: BannerView) {
            logger.info("Banner impression recorded.")
        }

        private func scheduleLoad(after delay: TimeInterval) {
            cancelRetry()
            let work = DispatchWorkItem { [weak self] in
                self?.retryWorkItem = nil
                self?.loadIfNeeded()
            }
            retryWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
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

struct StoryBannerAdSection: View {
    var body: some View {
        EmptyView()
    }
}
#endif
