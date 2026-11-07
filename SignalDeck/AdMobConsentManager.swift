//
//  AdMobConsentManager.swift
//  SignalDeck
//
//  Requests UMP consent at launch and gates all ad requests on consent status.
//

import SwiftUI
import Combine

#if canImport(UserMessagingPlatform) && canImport(GoogleMobileAds)
import UserMessagingPlatform
import GoogleMobileAds

@MainActor
final class AdMobConsentManager: ObservableObject {
    @Published private(set) var canRequestAds = false
    @Published private(set) var isMobileAdsInitialized = false
    @Published private(set) var privacyOptionsRequired = false

    private var didRequestConsentUpdate = false
    private var didStartMobileAds = false

    func requestConsentAndStart() {
        guard !didRequestConsentUpdate else { return }
        didRequestConsentUpdate = true

        let parameters = RequestParameters()
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }

                if let error {
                    NSLog("AdMob consent update failed: \(error.localizedDescription)")
                }

                // A previous valid consent choice may already allow ads. Check it
                // immediately, then check again after any required form is dismissed.
                self.refreshConsentState()

                do {
                    try await ConsentForm.loadAndPresentIfRequired(from: nil)
                } catch {
                    NSLog("AdMob consent form failed: \(error.localizedDescription)")
                }

                self.refreshConsentState()
            }
        }
    }

    func presentPrivacyOptions() {
        guard privacyOptionsRequired else { return }

        Task { @MainActor in
            do {
                try await ConsentForm.presentPrivacyOptionsForm(from: nil)
            } catch {
                NSLog("AdMob privacy options failed: \(error.localizedDescription)")
            }
            refreshConsentState()
        }
    }

    private func refreshConsentState() {
        canRequestAds = ConsentInformation.shared.canRequestAds
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required

        guard canRequestAds, !didStartMobileAds else { return }
        didStartMobileAds = true
        AdMobManager.start { [weak self] in
            Task { @MainActor [weak self] in
                self?.isMobileAdsInitialized = true
            }
        }
    }
}
#else
@MainActor
final class AdMobConsentManager: ObservableObject {
    @Published private(set) var canRequestAds = false
    @Published private(set) var isMobileAdsInitialized = false
    @Published private(set) var privacyOptionsRequired = false
    func requestConsentAndStart() {}
    func presentPrivacyOptions() {}
}
#endif
