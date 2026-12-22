//
//  HomeBannerAdView.swift
//  SignalDeck
//
//  Banner ads for the Home and Coverage screens, with a Remove Ads offer in
//  their place when no ad loads.
//

import SwiftUI

/// Where a banner appears. Each placement has its own ad unit and size.
enum BannerPlacement {
    /// Pinned to the bottom of Home: a full-width adaptive banner.
    case home
    /// The end of the scrolling Coverage list: a 300x250 rectangle.
    case coverage

    @MainActor
    var adUnitID: String {
        switch self {
        case .home: AdMobManager.bannerUnitID
        case .coverage: AdMobManager.coverageBannerUnitID
        }
    }
}

#if canImport(GoogleMobileAds) && canImport(UIKit)
import GoogleMobileAds
import os.log
import UIKit

struct HomeBannerAdView: View {
    private let placement: BannerPlacement
    private var consent = AdConsentGate.shared
    private var removeAds = RemoveAdsStore.shared

    @State private var width: CGFloat = 0
    @State private var loadFailed = false

    init(placement: BannerPlacement) {
        self.placement = placement
    }

    var body: some View {
        // No ad request before consent allows it, and none after Remove Ads.
        if !removeAds.isAdFree {
            VStack(spacing: 0) {
                if consent.canRequestAds {
                    if width > 0 { banner }
                    if loadFailed { RemoveAdsFallbackRow() }
                } else if consent.finished && !consent.isStarting {
                    RemoveAdsFallbackRow()
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                guard newWidth != width else { return }
                width = newWidth
                loadFailed = false
            }
        }
    }

    private var banner: some View {
        let size = adSize
        return BannerAdRepresentable(
            adUnitID: placement.adUnitID,
            adSize: size,
            loadFailed: $loadFailed
        )
        // Reserve the ad's space up front so it appears without the layout
        // jumping. After a failed load the slot closes, but the banner stays
        // in place so it can retry.
        .frame(width: size.size.width, height: size.size.height)
        .opacity(loadFailed ? 0 : 1)
        .allowsHitTesting(!loadFailed)
        .frame(height: loadFailed ? 0 : size.size.height)
        // Ads are not article content, so VoiceOver skips them.
        .accessibilityHidden(true)
        // A new width needs a new ad size, and so a new banner.
        .id(width)
    }

    private var adSize: AdSize {
        switch placement {
        case .home: largeAnchoredAdaptiveBanner(width: width)
        case .coverage: AdSizeMediumRectangle
        }
    }
}

/// Offers Remove Ads where an ad would have been. Empty until the App Store
/// has returned the product, since it could not be bought.
private struct RemoveAdsFallbackRow: View {
    private var store = RemoveAdsStore.shared

    init() {}

    var body: some View {
        if let price = store.displayPrice {
            HStack(spacing: 12) {
                Text("Prefer no ads?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Remove Ads – \(price)") {
                    Task { await store.purchase() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isPurchasing)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let adUnitID: String
    let adSize: AdSize
    @Binding var loadFailed: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        context.coordinator.bannerView = banner
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        context.coordinator.onLoadResult = { failed in
            if loadFailed != failed { loadFailed = failed }
        }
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
        var onLoadResult: ((_ failed: Bool) -> Void)?

        func loadIfNeeded() {
            // A pending retry already covers a failed load.
            guard !isLoaded, !isLoading, retryWorkItem == nil else { return }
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
            onLoadResult?(false)
            logger.info("Banner ad loaded successfully.")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            isLoading = false
            logger.error("Banner ad failed to load: \(error.localizedDescription)")
            // A failed refresh leaves the current ad up, and the SDK refreshes
            // again by itself.
            guard !isLoaded else { return }
            onLoadResult?(true)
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
    let placement: BannerPlacement

    var body: some View {
        EmptyView()
    }
}
#endif
