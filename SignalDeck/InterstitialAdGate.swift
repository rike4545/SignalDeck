// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation

@MainActor
final class InterstitialAdGate {
    static let shared = InterstitialAdGate()

    private let defaults: UserDefaults
    private let lastPresentationKey = "ad_interstitial_last_presentation_at"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func canPresent(now: Date = .now) -> Bool {
        guard let lastPresentation = defaults.object(forKey: lastPresentationKey) as? Date else {
            return true
        }

        return now.timeIntervalSince(lastPresentation) >= AdMobConfig.interstitialMinimumInterval
    }

    func secondsUntilEligible(now: Date = .now) -> TimeInterval {
        guard let lastPresentation = defaults.object(forKey: lastPresentationKey) as? Date else {
            return 0
        }

        let elapsed = now.timeIntervalSince(lastPresentation)
        return max(0, AdMobConfig.interstitialMinimumInterval - elapsed)
    }

    func recordPresentation(at date: Date = .now) {
        defaults.set(date, forKey: lastPresentationKey)
    }
}
