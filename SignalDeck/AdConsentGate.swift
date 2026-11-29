import AppTrackingTransparency
import GoogleMobileAds
import SwiftUI
import UIKit
import UserMessagingPlatform

/// Gathers ad consent before any ad is requested: Google's consent form (shown
/// in the EEA, UK and Switzerland, as configured under Privacy & messaging in
/// AdMob), then Apple's tracking prompt, then starts the Mobile Ads SDK.
/// Someone who declines still gets the app, with limited non-personalized ads.
@MainActor
@Observable
final class AdConsentGate {
    static let shared = AdConsentGate()

    /// True once consent allows ad requests and the SDK has started.
    private(set) var canRequestAds = false

    /// True where UMP requires a privacy-options entry point (EEA, UK).
    private(set) var privacyOptionsRequired = false

    private var isRunning = false
    private var finished = false

    private init() {}

    /// Runs the whole flow once per launch. Safe to call repeatedly.
    /// Pass `skipAds: true` for someone who bought Remove Ads.
    func gatherConsentAndStartAds(skipAds: Bool = false) async {
        guard !isRunning, !finished else { return }
        isRunning = true
        defer {
            isRunning = false
            finished = true
            AdSupportCenter.shared.consentFlowDidFinish()
        }
        guard !skipAds else { return }

        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
        } catch {
            print("Ad consent flow error: \(error.localizedDescription)")
        }
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required

        // Tracking prompt after the consent form so the two never stack, and
        // before the SDK starts so the first request can use the IDFA.
        await requestTrackingAuthorizationIfNeeded()

        if ConsentInformation.shared.canRequestAds {
            _ = await MobileAds.shared.start()
            canRequestAds = true
        }
    }

    /// Opens Google's privacy options so the person can change their choice.
    func presentPrivacyOptions() async {
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
        } catch {
            print("Privacy options error: \(error.localizedDescription)")
        }
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        AdSupportCenter.shared.evaluate()
    }

    private func requestTrackingAuthorizationIfNeeded() async {
        // Only apps that declare a tracking purpose may ask.
        guard Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription") != nil,
              ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        // iOS drops the prompt unless the app is active, so wait briefly.
        for _ in 0..<25 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard UIApplication.shared.applicationState == .active else { return }
        _ = await ATTrackingManager.requestTrackingAuthorization()
    }
}

/// "Ad privacy choices" row for Settings. Shows only where Google requires it.
@MainActor
struct AdPrivacyChoicesButton: View {
    private var gate = AdConsentGate.shared

    var body: some View {
        if gate.privacyOptionsRequired {
            Button("Ad Privacy Choices") {
                Task { await gate.presentPrivacyOptions() }
            }
        }
    }
}
