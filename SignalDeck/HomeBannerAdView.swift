//
//  HomeBannerAdView.swift
//  SignalDeck
//
//  Anchored adaptive banner placement for the Home screen.
//

import SwiftUI

#if canImport(GoogleMobileAds) && canImport(UIKit)
import Combine
import GoogleMobileAds
import os.log
import UIKit

struct HomeBannerAdView: View {
    @StateObject private var loadState = BannerLoadState()
    private var consent = AdConsentGate.shared
    private var removeAds = RemoveAdsStore.shared

    var body: some View {
        // No ad request before consent allows it, and none after Remove Ads.
        if consent.canRequestAds && !removeAds.isAdFree {
            banner
        }
    }

    private var banner: some View {
        // Sized from its container, not the screen, so it follows the inner
        // and outer displays (and folding) on iPhone Duo, Split View and
        // iPhone Mirroring.
        GeometryReader { proxy in
            BannerAdRepresentable(
                adUnitID: AdMobManager.bannerUnitID,
                loadState: loadState,
                width: proxy.size.width
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(1, loadState.currentHeight))
        .clipped()
        .animation(.easeInOut(duration: 0.2), value: loadState.currentHeight)
    }
}

private final class BannerLoadState: ObservableObject {
    @Published var currentHeight: CGFloat = 0
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let adUnitID: String
    let loadState: BannerLoadState
    /// Width of the container the banner sits in.
    let width: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(loadState: loadState)
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: .zero)
        container.backgroundColor = .clear

        let banner = BannerView()
        banner.adUnitID = adUnitID
        banner.rootViewController = UIApplication.shared.topViewController
        banner.delegate = context.coordinator
        banner.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(banner)

        NSLayoutConstraint.activate([
            banner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            banner.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])

        context.coordinator.bannerView = banner
        context.coordinator.configureAndLoadInitialBanner(width: width)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let banner = context.coordinator.bannerView else { return }

        if banner.adUnitID != adUnitID {
            banner.adUnitID = adUnitID
        }

        banner.rootViewController = uiView.window?.rootViewController ?? UIApplication.shared.topViewController

        let availableWidth = width
        guard availableWidth > 0 else { return }

        let adaptiveSize = currentOrientationAnchoredAdaptiveBanner(width: availableWidth)
        if adaptiveSize.size.width != context.coordinator.currentSize.size.width ||
            adaptiveSize.size.height != context.coordinator.currentSize.size.height {
            context.coordinator.currentSize = adaptiveSize
            banner.adSize = adaptiveSize
            context.coordinator.loadBanner()
        }
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        private let logger = Logger(subsystem: "Me.SignalDeck", category: "AdMobBanner")
        private var retryWorkItem: DispatchWorkItem?
        private let loadState: BannerLoadState

        var bannerView: BannerView?
        var currentSize: AdSize = AdSizeInvalid

        init(loadState: BannerLoadState) {
            self.loadState = loadState
        }

        func loadBanner() {
            retryWorkItem?.cancel()
            bannerView?.load(Request())
            logger.debug("Banner load requested.")
        }

        func configureAndLoadInitialBanner(width containerWidth: CGFloat) {
            guard let bannerView, containerWidth > 0 else { return }
            let width = max(320, containerWidth)
            currentSize = currentOrientationAnchoredAdaptiveBanner(width: width)
            bannerView.adSize = currentSize
            loadBanner()
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            loadState.currentHeight = max(50, currentSize.size.height)
            logger.info("Banner ad loaded successfully.")
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            loadState.currentHeight = 0
            logger.error("Banner ad failed to load: \(error.localizedDescription)")
            scheduleRetry()
        }

        func bannerViewDidRecordImpression(_ bannerView: BannerView) {
            logger.info("Banner impression recorded.")
        }

        private func scheduleRetry() {
            retryWorkItem?.cancel()

            let work = DispatchWorkItem { [weak self] in
                self?.loadBanner()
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
