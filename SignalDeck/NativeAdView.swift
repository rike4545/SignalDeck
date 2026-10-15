// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import Combine
import GoogleMobileAds
import UIKit

struct HeadlinesNativeAdCard: View {
    @StateObject private var viewModel: NativeAdvancedAdViewModel

    init(adUnitID: String = AdMobConfig.activeNativeUnitID) {
        _viewModel = StateObject(wrappedValue: NativeAdvancedAdViewModel(adUnitID: adUnitID))
    }

    var body: some View {
        Group {
            if viewModel.nativeAd != nil {
                NativeAdvancedAdContainer(viewModel: viewModel)
                    .frame(minHeight: 300)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Sponsored advertisement")
            } else {
                Color.clear
                    .frame(height: 0)
                    .accessibilityHidden(true)
            }
        }
        .task {
            viewModel.loadAdIfNeeded()
        }
    }
}

@MainActor
final class NativeAdvancedAdViewModel: NSObject, ObservableObject, NativeAdLoaderDelegate, AdLoaderDelegate {
    @Published private(set) var nativeAd: NativeAd?

    private let adUnitID: String
    private var adLoader: AdLoader?
    private var isLoading = false
    private var didFail = false

    init(adUnitID: String) {
        self.adUnitID = adUnitID
        super.init()
    }

    func loadAdIfNeeded() {
        guard nativeAd == nil, !isLoading, !didFail else { return }

        isLoading = true
        let mediaOptions = NativeAdMediaAdLoaderOptions()
        mediaOptions.mediaAspectRatio = .landscape

        let loader = AdLoader(
            adUnitID: adUnitID,
            rootViewController: nil,
            adTypes: [.native],
            options: [mediaOptions]
        )
        loader.delegate = self
        adLoader = loader
        loader.load(Request())
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        isLoading = false
        didFail = false
        self.nativeAd = nativeAd
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        isLoading = false
        didFail = true

        #if DEBUG
        print("Native ad failed to load: \(error.localizedDescription)")
        #endif
    }
}

private struct NativeAdvancedAdContainer: UIViewRepresentable {
    @ObservedObject var viewModel: NativeAdvancedAdViewModel

    func makeUIView(context: Context) -> Road123NativeAdView {
        Road123NativeAdView()
    }

    func updateUIView(_ uiView: Road123NativeAdView, context: Context) {
        guard let nativeAd = viewModel.nativeAd else { return }
        uiView.populate(with: nativeAd)
    }
}

private final class Road123NativeAdView: NativeAdView {
    private let badgeLabel = PaddingLabel()
    private let headlineLabel = UILabel()
    private let bodyLabel = UILabel()
    private let advertiserLabel = UILabel()
    private let callToActionButton = UIButton(type: .system)
    private let iconImageView = UIImageView()
    private let mediaAssetView = MediaView()
    private let iconContainer = UIView()
    private let adChoicesOverlayView = AdChoicesView()
    private var mediaHeightConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureViewHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func populate(with nativeAd: NativeAd) {
        headlineLabel.text = nativeAd.headline
        bodyLabel.text = nativeAd.body
        bodyLabel.isHidden = nativeAd.body == nil

        let advertiserText = nativeAd.advertiser ?? nativeAd.store
        advertiserLabel.text = advertiserText
        advertiserLabel.isHidden = advertiserText == nil

        callToActionButton.setTitle(nativeAd.callToAction, for: .normal)
        callToActionButton.isHidden = nativeAd.callToAction == nil
        callToActionButton.isUserInteractionEnabled = false

        iconImageView.image = nativeAd.icon?.image
        iconContainer.isHidden = nativeAd.icon == nil

        mediaAssetView.mediaContent = nativeAd.mediaContent
        updateMediaAspectRatio(for: nativeAd.mediaContent.aspectRatio)

        nativeAd.mediaContent.videoController.delegate = nil
        self.nativeAd = nativeAd
    }

    private func configureViewHierarchy() {
        backgroundColor = UIColor.secondarySystemBackground
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.cgColor
        clipsToBounds = true
        layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

        badgeLabel.text = "Ad"
        badgeLabel.font = .preferredFont(forTextStyle: .caption2).bold()
        badgeLabel.textColor = .label
        badgeLabel.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.3)
        badgeLabel.layer.cornerRadius = 8
        badgeLabel.layer.cornerCurve = .continuous
        badgeLabel.clipsToBounds = true
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        adChoicesOverlayView.translatesAutoresizingMaskIntoConstraints = false

        headlineLabel.font = .preferredFont(forTextStyle: .headline)
        headlineLabel.textColor = .label
        headlineLabel.numberOfLines = 3
        headlineLabel.translatesAutoresizingMaskIntoConstraints = false

        bodyLabel.font = .preferredFont(forTextStyle: .subheadline)
        bodyLabel.textColor = .secondaryLabel
        bodyLabel.numberOfLines = 3
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false

        advertiserLabel.font = .preferredFont(forTextStyle: .caption1)
        advertiserLabel.textColor = .tertiaryLabel
        advertiserLabel.numberOfLines = 1
        advertiserLabel.translatesAutoresizingMaskIntoConstraints = false

        callToActionButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        callToActionButton.setTitleColor(.white, for: .normal)
        callToActionButton.titleLabel?.lineBreakMode = .byTruncatingTail
        callToActionButton.titleLabel?.adjustsFontSizeToFitWidth = true
        callToActionButton.titleLabel?.minimumScaleFactor = 0.75
        callToActionButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        callToActionButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        callToActionButton.backgroundColor = .systemBlue
        callToActionButton.contentEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        callToActionButton.layer.cornerRadius = 12
        callToActionButton.layer.cornerCurve = .continuous
        callToActionButton.translatesAutoresizingMaskIntoConstraints = false

        iconImageView.contentMode = .scaleAspectFill
        iconImageView.clipsToBounds = true
        iconImageView.layer.cornerRadius = 12
        iconImageView.layer.cornerCurve = .continuous
        iconImageView.translatesAutoresizingMaskIntoConstraints = false

        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconImageView)

        mediaAssetView.translatesAutoresizingMaskIntoConstraints = false
        mediaAssetView.backgroundColor = UIColor.tertiarySystemBackground
        mediaAssetView.clipsToBounds = true
        mediaAssetView.layer.cornerRadius = 14
        mediaAssetView.layer.cornerCurve = .continuous

        let topRow = UIStackView(arrangedSubviews: [badgeLabel, UIView(), adChoicesOverlayView])
        topRow.alignment = .center
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let footerRow = UIStackView(arrangedSubviews: [iconContainer, UIView(), callToActionButton])
        footerRow.alignment = .center
        footerRow.spacing = 12
        footerRow.translatesAutoresizingMaskIntoConstraints = false

        addSubview(topRow)
        addSubview(headlineLabel)
        addSubview(bodyLabel)
        addSubview(mediaAssetView)
        addSubview(advertiserLabel)
        addSubview(footerRow)

        mediaView = mediaAssetView
        headlineView = headlineLabel
        bodyView = bodyLabel
        advertiserView = advertiserLabel
        iconView = iconImageView
        callToActionView = callToActionButton
        adChoicesView = adChoicesOverlayView

        NSLayoutConstraint.activate([
            topRow.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            topRow.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            topRow.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),

            adChoicesOverlayView.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
            adChoicesOverlayView.heightAnchor.constraint(equalToConstant: 20),

            badgeLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 15),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 15),

            headlineLabel.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 12),
            headlineLabel.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            headlineLabel.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),

            bodyLabel.topAnchor.constraint(equalTo: headlineLabel.bottomAnchor, constant: 8),
            bodyLabel.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),

            mediaAssetView.topAnchor.constraint(equalTo: bodyLabel.bottomAnchor, constant: 12),
            mediaAssetView.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            mediaAssetView.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            mediaAssetView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),

            advertiserLabel.topAnchor.constraint(equalTo: mediaAssetView.bottomAnchor, constant: 12),
            advertiserLabel.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            advertiserLabel.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),

            footerRow.topAnchor.constraint(equalTo: advertiserLabel.bottomAnchor, constant: 12),
            footerRow.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            footerRow.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            footerRow.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),

            iconContainer.widthAnchor.constraint(equalToConstant: 52),
            iconContainer.heightAnchor.constraint(equalToConstant: 52),

            iconImageView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
            iconImageView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
            iconImageView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
            iconImageView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor),
        ])

        let defaultMediaHeight = mediaAssetView.heightAnchor.constraint(equalTo: mediaAssetView.widthAnchor, multiplier: 9 / 16)
        defaultMediaHeight.priority = .defaultHigh
        defaultMediaHeight.isActive = true
        mediaHeightConstraint = defaultMediaHeight
    }

    private func updateMediaAspectRatio(for aspectRatio: CGFloat) {
        mediaHeightConstraint?.isActive = false

        let ratio = aspectRatio > 0 ? (1 / aspectRatio) : (9 / 16)
        let newConstraint = mediaAssetView.heightAnchor.constraint(equalTo: mediaAssetView.widthAnchor, multiplier: ratio)
        newConstraint.priority = .required
        newConstraint.isActive = true
        mediaHeightConstraint = newConstraint
    }
}

private final class PaddingLabel: UILabel {
    private let insets = UIEdgeInsets(top: 5, left: 8, bottom: 5, right: 8)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }
}

private extension UIFont {
    func bold() -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(.traitBold) else {
            return self
        }

        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
