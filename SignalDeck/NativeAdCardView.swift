//
//  NativeAdCardView.swift
//  SignalDeck
//
//  Google native advanced ad, rendered as a clearly attributed feed card.
//

import SwiftUI
import Combine

#if canImport(GoogleMobileAds) && canImport(UIKit)
import GoogleMobileAds
import UIKit

struct NativeAdCardView: View {
    @EnvironmentObject private var consentManager: AdMobConsentManager
    @StateObject private var viewModel = NativeAdViewModel()
    @State private var availableWidth: CGFloat = 320

    private func cardHeight(for ad: NativeAd, width: CGFloat) -> CGFloat {
        let ratio = ad.mediaContent.aspectRatio
        let mediaHeight = ratio > 0
            ? min(280, max(140, width / CGFloat(ratio)))
            : 166
        return 230 + mediaHeight
    }

    var body: some View {
        Group {
            if let nativeAd = viewModel.nativeAd {
                NativeAdRepresentable(nativeAd: nativeAd)
                    .frame(height: cardHeight(for: nativeAd, width: availableWidth))
                    .frame(maxWidth: .infinity)
                    .background {
                        GeometryReader { geometry in
                            Color.clear
                                .onAppear { availableWidth = geometry.size.width }
                                .onChange(of: geometry.size.width) { _, newWidth in
                                    availableWidth = newWidth
                                }
                        }
                    }
            }
        }
        .onAppear {
            viewModel.loadAdIfAllowed(consentManager.canRequestAds && consentManager.isMobileAdsInitialized)
        }
        .onChange(of: consentManager.canRequestAds) { _, allowed in
            viewModel.loadAdIfAllowed(allowed && consentManager.isMobileAdsInitialized)
        }
        .onChange(of: consentManager.isMobileAdsInitialized) { _, initialized in
            viewModel.loadAdIfAllowed(consentManager.canRequestAds && initialized)
        }
    }
}

private final class NativeAdViewModel: NSObject, ObservableObject, NativeAdLoaderDelegate {
    @Published private(set) var nativeAd: NativeAd?

    private var adLoader: AdLoader?
    private var didRequestAd = false
    private var consentAllowsAds = false
    private var retryTask: Task<Void, Never>?
    private var retryCount = 0
    private let maximumRetries = 3

    func loadAdIfAllowed(_ allowed: Bool) {
        consentAllowsAds = allowed
        guard allowed else {
            retryTask?.cancel()
            retryTask = nil
            didRequestAd = false
            retryCount = 0
            nativeAd = nil
            return
        }
        guard !didRequestAd, nativeAd == nil else { return }
        didRequestAd = true
        retryTask?.cancel()

        // Debug builds stay ad-free unless a developer explicitly opts into
        // Google's test creative using the scheme launch argument.
        guard let adUnitID = AdMobManager.nativeAdUnitID else { return }

        let loader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: nil,
            adTypes: [.native],
            options: nil
        )
        loader.delegate = self
        adLoader = loader
        loader.load(Request())
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.consentAllowsAds else { return }
            self.retryTask?.cancel()
            self.retryTask = nil
            self.retryCount = 0
            self.nativeAd = nativeAd
        }
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        let message = error.localizedDescription
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NSLog("SignalDeck native ad failed to load: \(message)")
            self.didRequestAd = false

            guard self.consentAllowsAds, self.retryCount < self.maximumRetries else { return }
            self.retryCount += 1
            let delay = UInt64(2 << (self.retryCount - 1))

            self.retryTask?.cancel()
            self.retryTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                guard !Task.isCancelled, let self, self.consentAllowsAds, self.nativeAd == nil else { return }
                self.loadAdIfAllowed(self.consentAllowsAds)
            }
        }
    }

}

private struct NativeAdRepresentable: UIViewRepresentable {
    let nativeAd: NativeAd

    func makeUIView(context: Context) -> SignalDeckNativeAdView {
        SignalDeckNativeAdView(frame: .zero)
    }

    func updateUIView(_ uiView: SignalDeckNativeAdView, context: Context) {
        uiView.populate(with: nativeAd)
    }
}

private final class SignalDeckNativeAdView: NativeAdView {
    private let attributionLabel = UILabel()
    private let advertiserLabel = UILabel()
    private let iconImageView = UIImageView()
    private let headlineLabel = UILabel()
    private let mediaAssetView = MediaView()
    private let bodyLabel = UILabel()
    private let callToActionLabel = UILabel()
    private let contentStack = UIStackView()
    private var mediaAspectRatioConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func populate(with ad: NativeAd) {
        headlineLabel.text = ad.headline
        advertiserLabel.text = ad.advertiser
        advertiserLabel.isHidden = ad.advertiser == nil

        bodyLabel.text = ad.body
        bodyLabel.isHidden = ad.body == nil

        iconImageView.image = ad.icon?.image
        iconImageView.isHidden = ad.icon?.image == nil

        mediaAssetView.mediaContent = ad.mediaContent
        mediaAspectRatioConstraint?.isActive = false
        if ad.mediaContent.aspectRatio > 0 {
            mediaAspectRatioConstraint = mediaAssetView.heightAnchor.constraint(
                equalTo: mediaAssetView.widthAnchor,
                multiplier: 1 / CGFloat(ad.mediaContent.aspectRatio)
            )
        } else {
            mediaAspectRatioConstraint = mediaAssetView.heightAnchor.constraint(equalToConstant: 166)
        }
        mediaAspectRatioConstraint?.isActive = true
        callToActionLabel.text = ad.callToAction
        callToActionLabel.isHidden = ad.callToAction == nil

        // Register every clickable asset with NativeAdView before associating the ad.
        headlineView = headlineLabel
        advertiserView = advertiserLabel
        iconView = iconImageView
        mediaView = mediaAssetView
        bodyView = bodyLabel
        callToActionView = callToActionLabel
        callToActionView?.isUserInteractionEnabled = false
        nativeAd = ad
    }

    private func configureLayout() {
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.withAlphaComponent(0.35).cgColor
        clipsToBounds = true

        attributionLabel.text = "Ad"
        attributionLabel.font = .systemFont(ofSize: 10, weight: .heavy)
        attributionLabel.textColor = .white
        attributionLabel.backgroundColor = UIColor(red: 1, green: 0.38, blue: 0.20, alpha: 1)
        attributionLabel.textAlignment = .center
        attributionLabel.layer.cornerRadius = 5
        attributionLabel.clipsToBounds = true
        attributionLabel.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            attributionLabel.widthAnchor.constraint(equalToConstant: 30),
            attributionLabel.heightAnchor.constraint(equalToConstant: 20)
        ])

        advertiserLabel.font = .preferredFont(forTextStyle: .caption1)
        advertiserLabel.textColor = .secondaryLabel
        advertiserLabel.numberOfLines = 1
        advertiserLabel.lineBreakMode = .byTruncatingTail

        iconImageView.contentMode = .scaleAspectFit
        iconImageView.layer.cornerRadius = 9
        iconImageView.clipsToBounds = true
        NSLayoutConstraint.activate([
            iconImageView.widthAnchor.constraint(equalToConstant: 44),
            iconImageView.heightAnchor.constraint(equalToConstant: 44)
        ])

        headlineLabel.font = .preferredFont(forTextStyle: .headline)
        headlineLabel.textColor = .label
        headlineLabel.numberOfLines = 2

        mediaAssetView.contentMode = .scaleAspectFill
        mediaAssetView.clipsToBounds = true
        mediaAssetView.layer.cornerRadius = 12

        bodyLabel.font = .preferredFont(forTextStyle: .subheadline)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 3

        callToActionLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        callToActionLabel.textColor = .white
        callToActionLabel.textAlignment = .center
        callToActionLabel.backgroundColor = UIColor(red: 1, green: 0.38, blue: 0.20, alpha: 1)
        callToActionLabel.layer.cornerRadius = 10
        callToActionLabel.clipsToBounds = true
        callToActionLabel.heightAnchor.constraint(equalToConstant: 40).isActive = true

        let attributionRow = UIStackView(arrangedSubviews: [
            attributionLabel, advertiserLabel, UIView()
        ])
        attributionRow.axis = .horizontal
        attributionRow.alignment = .center
        attributionRow.spacing = 8
        attributionRow.heightAnchor.constraint(equalToConstant: 22).isActive = true
        attributionRow.arrangedSubviews.last?.widthAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true

        let headlineRow = UIStackView(arrangedSubviews: [iconImageView, headlineLabel])
        headlineRow.axis = .horizontal
        headlineRow.alignment = .center
        headlineRow.spacing = 10

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.distribution = .fill
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(attributionRow)
        contentStack.addArrangedSubview(headlineRow)
        contentStack.addArrangedSubview(mediaAssetView)
        contentStack.addArrangedSubview(bodyLabel)
        contentStack.addArrangedSubview(callToActionLabel)

        addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -14)
        ])
    }
}
#else
struct NativeAdCardView: View {
    var body: some View { EmptyView() }
}
#endif
