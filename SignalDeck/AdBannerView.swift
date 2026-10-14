// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import GoogleMobileAds

private enum BannerCardStyle {
    static let borderColor = Color(red: 0.835, green: 0.835, blue: 0.835)
}

struct HeadlinesBannerCard: View {
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ad")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            BannerHostView(adUnitID: AdMobConfig.activeBannerUnitID)
                .frame(height: 60)
                .frame(maxWidth: .infinity)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.compactCardCornerRadius, style: .continuous)
                .stroke(appSettings.effectiveHighContrast ? BrandTheme.border(for: true) : BannerCardStyle.borderColor, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Advertisement")
    }
}

struct ReaderBannerStrip: View {
    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Sponsored")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)

            BannerHostView(adUnitID: AdMobConfig.activeBannerUnitID)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(BrandTheme.chromeSurface(for: appSettings.effectiveHighContrast))
        .overlay(alignment: .top) {
            Rectangle()
                .fill((appSettings.effectiveHighContrast ? BrandTheme.border(for: true) : BannerCardStyle.borderColor).opacity(0.8))
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill((appSettings.effectiveHighContrast ? BrandTheme.border(for: true) : BannerCardStyle.borderColor).opacity(0.8))
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sponsored advertisement")
    }
}

private struct BannerHostView: UIViewControllerRepresentable {
    let adUnitID: String

    func makeUIViewController(context: Context) -> BannerViewController {
        BannerViewController(adUnitID: adUnitID)
    }

    func updateUIViewController(_ uiViewController: BannerViewController, context: Context) {
        uiViewController.refreshBannerSize()
    }
}

private final class BannerViewController: UIViewController {
    private let adUnitID: String
    private let bannerView = BannerView(adSize: AdSizeBanner)
    private var hasLoadedAd = false
    private var currentWidth: CGFloat = 0

    init(adUnitID: String) {
        self.adUnitID = adUnitID
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .clear
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.adUnitID = adUnitID
        bannerView.rootViewController = self

        view.addSubview(bannerView)

        NSLayoutConstraint.activate([
            bannerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            bannerView.topAnchor.constraint(equalTo: view.topAnchor),
            bannerView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        loadBannerIfNeeded()
    }

    func refreshBannerSize() {
        let adWidth = view.bounds.inset(by: view.safeAreaInsets).width
        guard adWidth > 0, abs(adWidth - currentWidth) > 0.5 else { return }

        currentWidth = adWidth
        bannerView.adSize = currentOrientationAnchoredAdaptiveBanner(width: adWidth)
        loadBannerIfNeeded(force: hasLoadedAd)
    }

    private func loadBannerIfNeeded(force: Bool = false) {
        guard view.bounds.width > 0 else { return }
        if hasLoadedAd && !force { return }
        hasLoadedAd = true
        bannerView.load(Request())
    }
}
