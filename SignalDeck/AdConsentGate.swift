import AppTrackingTransparency
import GoogleMobileAds
import SwiftUI
import UIKit
import UserMessagingPlatform

/// Gathers ad consent before any ad is requested: Google's consent form (shown
/// in the EEA, UK and Switzerland, as configured under Privacy & messaging in
/// AdMob), then Apple's tracking prompt, then starts the Mobile Ads SDK.
/// Someone who declines still gets the app, with ads that may be less relevant.
@MainActor
@Observable
final class AdConsentGate {
    static let shared = AdConsentGate()

    /// True once consent allows ad requests and the SDK has started, or has had
    /// `startupLimit` to do so.
    private(set) var canRequestAds = false

    /// True where UMP requires a privacy-options entry point (EEA, UK).
    private(set) var privacyOptionsRequired = false

    private var isRunning = false
    private var hasRun = false
    private var hasStartedSDK = false

    /// The SDK reports ready only when every mediation network has finished,
    /// which can take 30 seconds. Past this limit, request ads anyway; a slow
    /// network joins from a later request.
    private static let startupLimit: Duration = .seconds(4)

    private init() {}

    /// Runs the whole flow. Safe to call repeatedly: it does nothing while
    /// running or once ads have started.
    /// Pass `skipAds: true` for someone who bought Remove Ads.
    func gatherConsentAndStartAds(skipAds: Bool = false) async {
        guard !isRunning, !hasStartedSDK else { return }
        isRunning = true
        defer {
            isRunning = false
            hasRun = true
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

        startAdsIfAllowed()
    }

    /// Tries again on return to the foreground when the launch attempt could
    /// not start ads, for example because the device was offline.
    func retryIfNeeded(skipAds: Bool) async {
        guard hasRun, !skipAds else { return }
        await gatherConsentAndStartAds()
    }

    private func startAdsIfAllowed() {
        guard !hasStartedSDK, ConsentInformation.shared.canRequestAds else { return }
        hasStartedSDK = true
        Task {
            _ = await MobileAds.shared.start()
            markReady()
        }
        Task {
            try? await Task.sleep(for: Self.startupLimit)
            markReady()
        }
    }

    private func markReady() {
        if !canRequestAds { canRequestAds = true }
    }

    /// Opens Google's privacy options so the person can change their choice.
    func presentPrivacyOptions() async {
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
        } catch {
            print("Privacy options error: \(error.localizedDescription)")
        }
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        // The new choice may allow ads that were not allowed at launch.
        if !RemoveAdsStore.shared.isAdFree {
            startAdsIfAllowed()
        }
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
