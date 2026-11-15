//
//  ConsentManager.swift
//  SignalDeck
//
//  Google User Messaging Platform (UMP) consent flow for AdMob.
//
//  - Google requires a certified consent flow before ads are served to users in the EEA, UK and
//    Switzerland, and UMP also shows the state privacy messages configured in AdMob (for example
//    for regulated US states).
//  - The Mobile Ads SDK is NOT started, and no ad is requested, until consent allows it
//    (`canRequestAds`). Every ad placement already checks `AppExperienceStore.canShowAds`, which now
//    includes this.
//  - Returning users whose consent is already on file start ads immediately; the consent info update
//    still runs in parallel on every launch, as Google recommends.
//  - The form text and choices come from the message you publish in AdMob (Privacy & messaging).
//
//  Testing: add the launch argument `-UMPForceEEA` in a Debug build to simulate an EEA user.
//

import SwiftUI
import UIKit
import Observation
import GoogleMobileAds
import UserMessagingPlatform
import os.log

@MainActor
@Observable
final class ConsentManager {
    static let shared = ConsentManager()

    /// True once consent allows ad requests (or none is required). Ads must not load before this.
    private(set) var canRequestAds = false

    /// True when the app must offer a "Privacy Choices" entry point (Settings) so people can change their answer.
    private(set) var privacyOptionsRequired = false

    private var isGathering = false
    private var hasStartedAds = false
    private let logger = Logger(subsystem: "Me.SignalDeck", category: "Consent")

    private init() {
        // Status from a previous session is available immediately.
        refreshStatus()
    }

    /// Call once the UI is on screen (the form needs a view controller to present from).
    func gatherConsentAndStartAds() {
        guard !isGathering else { return }
        isGathering = true

        let parameters = RequestParameters()

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-UMPForceEEA") {
            let debugSettings = DebugSettings()
            debugSettings.geography = .EEA
            parameters.debugSettings = debugSettings
        }
        #endif

        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.logger.error("Consent info update failed: \(error.localizedDescription)")
                }

                // Shows Google's form only if one is required for this user; otherwise a no-op.
                ConsentForm.loadAndPresentIfRequired(from: Self.presentingViewController()) { [weak self] error in
                    Task { @MainActor in
                        guard let self else { return }
                        if let error {
                            self.logger.error("Consent form failed: \(error.localizedDescription)")
                        }
                        self.isGathering = false
                        self.refreshStatus()
                    }
                }
            }
        }

        // Someone who already gave (or didn't need to give) consent can see ads right away.
        refreshStatus()
    }

    /// Reopens the privacy choices form (shown in Settings when `privacyOptionsRequired`).
    func presentPrivacyOptions() {
        ConsentForm.presentPrivacyOptionsForm(from: Self.presentingViewController()) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.logger.error("Privacy options form failed: \(error.localizedDescription)")
                }
                self.refreshStatus()
            }
        }
    }

    // MARK: - Private

    private func refreshStatus() {
        let info = ConsentInformation.shared
        canRequestAds = info.canRequestAds
        privacyOptionsRequired = info.privacyOptionsRequirementStatus == .required
        if canRequestAds { startAdsIfNeeded() }
    }

    private func startAdsIfNeeded() {
        guard !hasStartedAds else { return }
        hasStartedAds = true
        MobileAds.shared.start(completionHandler: nil)
    }

    /// The top-most view controller of the foreground window, so the form can present over sheets too.
    private static func presentingViewController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard var top = windows.first(where: \.isKeyWindow)?.rootViewController else { return nil }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}
