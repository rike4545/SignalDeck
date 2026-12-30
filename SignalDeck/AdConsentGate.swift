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
    private(set) var canRequestAds = false {
        didSet {
            if canRequestAds { NativeAdStore.shared.preload() }
        }
    }

    /// True where UMP requires a privacy-options entry point (EEA, UK).
    private(set) var privacyOptionsRequired = false

    /// True once the consent flow has run, whatever its outcome.
    private(set) var hasRun = false

    /// True while the SDK is starting, before the first ad request.
    var isStarting: Bool { hasStartedSDK && !startupWaitOver }

    private var isRunning = false
    private var hasStartedSDK = false
    private var startupWaitOver = false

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
            try await updateConsentInfo()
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

    /// Refreshes consent. UMP can answer from the previous session as soon as
    /// the refresh begins, so ads start then instead of waiting for the network.
    /// A pending tracking prompt still comes first.
    private func updateConsentInfo() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
            if !needsTrackingPrompt {
                startAdsIfAllowed()
            }
        }
    }

    /// Starts the SDK once, when consent allows it. Later calls only bring
    /// `canRequestAds` in line with the current consent.
    private func startAdsIfAllowed() {
        if !hasStartedSDK, ConsentInformation.shared.canRequestAds {
            hasStartedSDK = true
            // The SDK may call back off the main thread.
            MobileAds.shared.start { @Sendable _ in
                Task { @MainActor in AdConsentGate.shared.endStartupWait() }
            }
            Task {
                try? await Task.sleep(for: Self.startupLimit)
                endStartupWait()
            }
        }
        updateCanRequestAds()
    }

    private func endStartupWait() {
        startupWaitOver = true
        updateCanRequestAds()
    }

    private func updateCanRequestAds() {
        let allowed = startupWaitOver && ConsentInformation.shared.canRequestAds
        if canRequestAds != allowed { canRequestAds = allowed }
    }

    /// Opens Google's privacy options so the person can change their choice.
    func presentPrivacyOptions() async {
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
        } catch {
            print("Privacy options error: \(error.localizedDescription)")
        }
        privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        // The new choice may allow ads that were not allowed at launch, or stop
        // ads that were.
        if !RemoveAdsStore.shared.isAdFree {
            startAdsIfAllowed()
        }
        AdSupportCenter.shared.evaluate()
    }

    /// Only apps that declare a tracking purpose may ask.
    private var needsTrackingPrompt: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription") != nil
            && ATTrackingManager.trackingAuthorizationStatus == .notDetermined
    }

    private func requestTrackingAuthorizationIfNeeded() async {
        guard needsTrackingPrompt else { return }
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
