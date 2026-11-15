// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import Foundation
import Observation

@MainActor
@Observable
final class AppExperienceStore {
    var hasCompletedOnboarding: Bool {
        didSet {
            defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
        }
    }

    var adsUnlockedForSession = false

    private let defaults: UserDefaults
    private var unlockTask: Task<Void, Never>?
    private var hasStartedSession = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
    }

    var shouldPresentOnboarding: Bool { false }

    /// Ads show only after the 30-second quiet start AND once consent allows ad requests (UMP).
    var canShowAds: Bool {
        adsUnlockedForSession && ConsentManager.shared.canRequestAds
    }

    func startSession() {
        guard !hasStartedSession else { return }
        hasStartedSession = true

        unlockTask?.cancel()
        unlockTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self else { return }
            self.adsUnlockedForSession = true
        }
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
    }

    private enum Keys {
        static let hasCompletedOnboarding = "app_has_completed_onboarding"
    }
}
