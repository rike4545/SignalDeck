// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import Observation
import GoogleMobileAds
import BackgroundTasks
import UserNotifications
import UIKit
import FirebaseCore
import WidgetKit
import SwiftData

enum AdMobConfig {
    static let appID = "ca-app-pub-9917450718827221~7971521877"
    static let localAD134BannerUnitID = "ca-app-pub-9917450718827221/8466345898"
    static let road123NativeUnitID = "ca-app-pub-9917450718827221/8387677009"
    static let debugBannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    static let debugNativeUnitID = "ca-app-pub-3940256099942544/3986624511"
    static let interstitialMinimumInterval: TimeInterval = 180

    static var activeBannerUnitID: String {
        #if DEBUG
        debugBannerUnitID
        #else
        localAD134BannerUnitID
        #endif
    }

    static var activeNativeUnitID: String {
        #if DEBUG
        debugNativeUnitID
        #else
        road123NativeUnitID
        #endif
    }
}

@main
struct SignalDeckApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appSettings = AppSettingsStore()
    @State private var appExperience = AppExperienceStore()
    @State private var notificationRouter = NotificationRouter()
    @StateObject private var stacksStore = StacksStore()

    init() {
        #if DEBUG
        MobileAds.shared.requestConfiguration.testDeviceIdentifiers = ["SIMULATOR"]
        #endif
        // The Mobile Ads SDK is started by ConsentManager once consent allows it (see ConsentManager.swift).
        HeadlinesBackgroundRefreshManager.shared.register()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let dynamicTypeSize = appSettings.dynamicTypeOverride {
                    ContentView()
                        .environment(\.dynamicTypeSize, dynamicTypeSize)
                } else {
                    ContentView()
                }
            }
            .environment(appSettings)
            .environment(appExperience)
            .environment(notificationRouter)
            .environmentObject(stacksStore)
            .modelContainer(StacksPersistence.shared)
            .task {
                // Give the first frame a moment so Google's consent form (if one is needed) has a window to present from.
                try? await Task.sleep(for: .milliseconds(600))
                ConsentManager.shared.gatherConsentAndStartAds()
            }
            .task {
                let stacksContext = ModelContext(StacksPersistence.shared)
                StacksPersistence.purgeStoredExcerpts(in: stacksContext)
                PresetSourceSeeder.seedIfEmpty(stacksContext)
            }
            .onAppear {
                BrandTheme.apply(style: appSettings.viewStyle)
                appDelegate.notificationRouter = notificationRouter
                appExperience.startSession()
                HeadlinesBackgroundRefreshManager.shared.updateScheduling(isEnabled: appSettings.backgroundRefreshEnabled)
                Task {
                    let cachedArticles = HeadlinesRepository.loadFromCache().articles
                    let allowed = await BreakingNewsNotificationManager.shared.syncPreference(
                        isEnabled: appSettings.breakingNewsEnabled,
                        currentArticles: cachedArticles
                    )
                    if appSettings.breakingNewsEnabled && !allowed {
                        appSettings.breakingNewsEnabled = false
                    }
                }
            }
            .onChange(of: appSettings.backgroundRefreshEnabled) { _, isEnabled in
                HeadlinesBackgroundRefreshManager.shared.updateScheduling(isEnabled: isEnabled)
            }
            .onChange(of: appSettings.viewStyle) { _, style in
                BrandTheme.apply(style: style)
            }
            .onChange(of: appSettings.breakingNewsEnabled) { _, isEnabled in
                Task {
                    let cachedArticles = HeadlinesRepository.loadFromCache().articles
                    let allowed = await BreakingNewsNotificationManager.shared.syncPreference(
                        isEnabled: isEnabled,
                        currentArticles: cachedArticles
                    )
                    if isEnabled && !allowed {
                        await MainActor.run {
                            appSettings.breakingNewsEnabled = false
                        }
                    }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .background else { return }
                HeadlinesBackgroundRefreshManager.shared.updateScheduling(isEnabled: appSettings.backgroundRefreshEnabled)
            }
            .onOpenURL { incomingURL in
                guard let route = AppLinks.route(for: incomingURL) else { return }
                notificationRouter.open(route: route)
            }
        }
    }
}

@MainActor
@Observable
final class NotificationRouter {
    var pendingArticleURL: URL?
    var pendingTab: RootTab?

    func open(route: AppRoute) {
        switch route {
        case .headlines:
            pendingTab = .headlines
        case .stacks:
            pendingTab = .stacks
        case .article(let url):
            pendingTab = .headlines
            pendingArticleURL = url
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var notificationRouter: NotificationRouter?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
    ) -> Bool {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        routeNotification(response.notification)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    private func routeNotification(_ notification: UNNotification) {
        guard let urlString = notification.request.content.userInfo["articleURL"] as? String,
              let url = URL(string: urlString) else { return }
        Task { @MainActor [weak self] in
            self?.notificationRouter?.open(route: .article(url))
        }
    }
}

final class HeadlinesBackgroundRefreshManager {
    static let shared = HeadlinesBackgroundRefreshManager()

    private let identifier = "com.signaldeck.headlines.refresh"
    private var hasRegistered = false

    private init() {}

    func register() {
        guard !hasRegistered else { return }
        hasRegistered = true
        hasRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handle(refreshTask)
        }
    }

    func updateScheduling(isEnabled: Bool) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        guard isEnabled else { return }

        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            #if DEBUG
            print("Failed to schedule headline refresh: \(error)")
            #endif
        }
    }

    private func handle(_ task: BGAppRefreshTask) {
        updateScheduling(isEnabled: UserDefaults.standard.object(forKey: "app_background_refresh_enabled") as? Bool ?? true)

        let refreshOperation = Task {
            do {
                let payload = try await HeadlinesRepository.refreshAndCache(force: true)
                await BreakingNewsNotificationManager.shared.processRefreshedArticles(payload.articles)
                let stacksOK = await StacksRefresh.run()
                task.setTaskCompleted(success: stacksOK)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }

        task.expirationHandler = {
            refreshOperation.cancel()
        }
    }
}

actor BreakingNewsNotificationManager {
    static let shared = BreakingNewsNotificationManager()

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let sharedDefaults = UserDefaults(suiteName: "group.Me.SignalDeck.shared")
    private let enabledKey = "app_breaking_news_enabled"
    private let seenIDsKey = "breaking_news_seen_article_ids"
    private let breakingArticleIDKey = "widget_breaking_article_id"
    private let breakingArticleDateKey = "widget_breaking_article_date"
    private let breakingAlertSensitivityKey = "app_breaking_alert_sensitivity"
    private let quietHoursEnabledKey = "app_quiet_hours_enabled"
    private let quietHoursStartMinutesKey = "app_quiet_hours_start_minutes"
    private let quietHoursEndMinutesKey = "app_quiet_hours_end_minutes"
    private let maxTrackedIDs = 300

    func syncPreference(isEnabled: Bool, currentArticles: [Article]) async -> Bool {
        if !isEnabled {
            clearWidgetBreakingState()
            mergeSeenIDs(currentArticles.map(\.id))
            return true
        }

        let granted = await requestAuthorizationIfNeeded()
        guard granted else { return false }

        mergeSeenIDs(currentArticles.map(\.id))
        return true
    }

    func processRefreshedArticles(_ articles: [Article]) async {
        let currentIDs = articles.map(\.id)
        guard defaults.bool(forKey: enabledKey) else {
            clearWidgetBreakingState()
            mergeSeenIDs(currentIDs)
            return
        }

        let granted = await requestAuthorizationIfNeeded()
        guard granted else { return }

        let seenIDs = Set(loadSeenIDs())
        let sensitivity = BreakingAlertSensitivity(rawValue: defaults.string(forKey: breakingAlertSensitivityKey) ?? "") ?? .standard
        let newArticles = articles.filter { !seenIDs.contains($0.id) }
        let breakingCandidate = newArticles.first { shouldNotify(for: $0, sensitivity: sensitivity) }

        if let article = breakingCandidate {
            recordWidgetBreakingState(for: article)

            if !isQuietHoursActive() {
                let content = UNMutableNotificationContent()
                content.title = "Breaking News"
                content.body = article.title
                if let topic = article.topics.first(where: { !$0.isEmpty }) {
                    content.subtitle = topic
                }
                content.sound = .default
                content.userInfo["articleURL"] = article.url.absoluteString

                let request = UNNotificationRequest(
                    identifier: "breaking-news-\(article.id)",
                    content: content,
                    trigger: nil
                )

                try? await center.add(request)
            }
        } else {
            clearWidgetBreakingStateIfExpired()
        }

        mergeSeenIDs(currentIDs)
    }

    private func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private func loadSeenIDs() -> [String] {
        defaults.stringArray(forKey: seenIDsKey) ?? []
    }

    private func mergeSeenIDs(_ newIDs: [String]) {
        guard !newIDs.isEmpty else { return }

        var ordered = loadSeenIDs()
        for id in newIDs {
            ordered.removeAll { $0 == id }
            ordered.append(id)
        }

        let limited = Array(ordered.suffix(maxTrackedIDs))
        defaults.set(limited, forKey: seenIDsKey)
    }

    private func recordWidgetBreakingState(for article: Article) {
        sharedDefaults?.set(article.id, forKey: breakingArticleIDKey)
        sharedDefaults?.set(article.publishedAt, forKey: breakingArticleDateKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "SignalDeckWidget")
    }

    private func clearWidgetBreakingState() {
        sharedDefaults?.removeObject(forKey: breakingArticleIDKey)
        sharedDefaults?.removeObject(forKey: breakingArticleDateKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "SignalDeckWidget")
    }

    private func clearWidgetBreakingStateIfExpired() {
        guard let recordedAt = sharedDefaults?.object(forKey: breakingArticleDateKey) as? Date else { return }
        let breakingWindow: TimeInterval = 6 * 60 * 60
        guard Date().timeIntervalSince(recordedAt) > breakingWindow else { return }
        clearWidgetBreakingState()
    }

    private func shouldNotify(for article: Article, sensitivity: BreakingAlertSensitivity) -> Bool {
        switch sensitivity {
        case .standard:
            return true
        case .focused:
            return containsAlertKeyword(article, keywords: focusedKeywords)
        case .majorOnly:
            return containsAlertKeyword(article, keywords: majorKeywords)
        }
    }

    private func containsAlertKeyword(_ article: Article, keywords: [String]) -> Bool {
        let haystack = ([article.title] + article.topics)
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return keywords.contains { keyword in
            haystack.contains(keyword)
        }
    }

    private var focusedKeywords: [String] {
        [
            "alert", "advisory", "closure", "evacuation", "flood", "fire", "storm", "severe",
            "police", "emergency", "power", "outage", "evacuate", "shelter", "warning", "hazard",
            "town board", "school", "budget", "hearing"
        ]
    }

    private var majorKeywords: [String] {
        [
            "emergency", "evacuation", "evacuate", "shooting", "homicide", "fatal", "fatality",
            "fire", "wildfire", "flood", "tornado", "hurricane", "severe", "alert", "warning",
            "hazard", "shelter", "lockdown", "explosion"
        ]
    }

    private func isQuietHoursActive() -> Bool {
        guard defaults.bool(forKey: quietHoursEnabledKey) else { return false }
        let startMinutes = defaults.object(forKey: quietHoursStartMinutesKey) as? Int ?? 22 * 60
        let endMinutes = defaults.object(forKey: quietHoursEndMinutesKey) as? Int ?? 6 * 60
        let now = Date()
        let minutes = Calendar.current.component(.hour, from: now) * 60 +
        Calendar.current.component(.minute, from: now)

        if startMinutes == endMinutes { return true }
        if startMinutes < endMinutes {
            return minutes >= startMinutes && minutes < endMinutes
        }
        return minutes >= startMinutes || minutes < endMinutes
    }
}
