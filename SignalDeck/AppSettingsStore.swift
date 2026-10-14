// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import Observation

enum AppViewStyle: String, CaseIterable, Identifiable {
    case classic
    case newsie
    case experimental

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic:
            return L10n.tr("Flagship")
        case .newsie:
            return L10n.tr("Ledger")
        case .experimental:
            return L10n.tr("Signal")
        }
    }

    var subtitle: String {
        switch self {
        case .classic:
            return L10n.tr("The signature SignalDeck look with bold contrast and strong headlines.")
        case .newsie:
            return L10n.tr("A restrained print-desk style built around paper tones and serif hierarchy.")
        case .experimental:
            return L10n.tr("A sharper live-desk style with cooler surfaces and brighter utility accents.")
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .classic:
            return L10n.tr("Uses the core SignalDeck visual identity with bold red accents.")
        case .newsie:
            return L10n.tr("Uses a quieter print-inspired palette with serif typography.")
        case .experimental:
            return L10n.tr("Uses a more urgent newsroom palette with cooler surfaces and brighter accents.")
        }
    }

    var previewAccent: Color {
        switch self {
        case .classic:
            return Color(hex: 0xE12025)
        case .newsie:
            return Color(hex: 0x111111)
        case .experimental:
            return Color(hex: 0x0C7C72)
        }
    }

    var previewSurface: Color {
        switch self {
        case .classic:
            return Color(lightHex: 0xFFF7F2, darkHex: 0x15181C)
        case .newsie:
            return Color(lightHex: 0xFFFDFC, darkHex: 0x181716)
        case .experimental:
            return Color(lightHex: 0xF3FFFC, darkHex: 0x0F1C1B)
        }
    }

    var previewHighlight: Color {
        switch self {
        case .classic:
            return Color(lightHex: 0xF3DED6, darkHex: 0x3D2124)
        case .newsie:
            return Color(lightHex: 0xEADDCB, darkHex: 0x332B24)
        case .experimental:
            return Color(lightHex: 0xD9ECF6, darkHex: 0x0F2430)
        }
    }

    var previewCornerRadius: CGFloat {
        switch self {
        case .classic:
            return 18
        case .newsie:
            return 8
        case .experimental:
            return 24
        }
    }
}

enum AppTextSizeOption: String, CaseIterable, Identifiable {
    case system
    case large
    case extraLarge
    case accessibility

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return L10n.tr("System Default")
        case .large:
            return L10n.tr("Large")
        case .extraLarge:
            return L10n.tr("Extra Large")
        case .accessibility:
            return L10n.tr("Accessibility")
        }
    }

    var dynamicTypeSize: DynamicTypeSize? {
        switch self {
        case .system:
            return nil
        case .large:
            return .xLarge
        case .extraLarge:
            return .xxxLarge
        case .accessibility:
            return .accessibility2
        }
    }

    var readerBodyPointSize: Int {
        switch self {
        case .system:
            return 19
        case .large:
            return 21
        case .extraLarge:
            return 23
        case .accessibility:
            return 28
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .system:
            return L10n.tr("Follows the iPhone text size setting.")
        case .large:
            return L10n.tr("Uses larger text throughout the app.")
        case .extraLarge:
            return L10n.tr("Uses very large text for easier reading.")
        case .accessibility:
            return L10n.tr("Uses accessibility-sized text throughout the app.")
        }
    }
}

enum FreshnessDelayOption: String, CaseIterable, Identifiable {
    case none
    case oneHour
    case threeHours
    case sixHours
    case twelveHours

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none:
            return L10n.tr("No Delay")
        case .oneHour:
            return L10n.tr("1 Hour")
        case .threeHours:
            return L10n.tr("3 Hours")
        case .sixHours:
            return L10n.tr("6 Hours")
        case .twelveHours:
            return L10n.tr("12 Hours")
        }
    }

    var delayInterval: TimeInterval {
        switch self {
        case .none:
            return 0
        case .oneHour:
            return 60 * 60
        case .threeHours:
            return 3 * 60 * 60
        case .sixHours:
            return 6 * 60 * 60
        case .twelveHours:
            return 12 * 60 * 60
        }
    }
}

enum BreakingAlertSensitivity: String, CaseIterable, Identifiable {
    case standard
    case focused
    case majorOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard:
            return L10n.tr("Standard")
        case .focused:
            return L10n.tr("Focused")
        case .majorOnly:
            return L10n.tr("Major Only")
        }
    }

    var subtitle: String {
        switch self {
        case .standard:
            return L10n.tr("Notify on any newly detected headline.")
        case .focused:
            return L10n.tr("Notify on public safety, weather, or government urgency.")
        case .majorOnly:
            return L10n.tr("Notify only on major alerts and emergencies.")
        }
    }
}

enum WidgetHeadlineMode: String, CaseIterable, Identifiable {
    case topHeadlines
    case breakingOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topHeadlines:
            return L10n.tr("Top Headlines")
        case .breakingOnly:
            return L10n.tr("Breaking Only")
        }
    }
}

@MainActor
@Observable
final class AppSettingsStore {
    static let requiredBlockedHosts = ["eastendlocal.com"]

    var viewStyle: AppViewStyle {
        didSet {
            defaults.set(viewStyle.rawValue, forKey: Keys.viewStyle)
        }
    }

    var textSizeOption: AppTextSizeOption {
        didSet {
            defaults.set(textSizeOption.rawValue, forKey: Keys.textSizeOption)
        }
    }

    var highContrastEnabled: Bool {
        didSet {
            defaults.set(highContrastEnabled, forKey: Keys.highContrastEnabled)
        }
    }

    var openLinksInBrowser: Bool {
        didSet {
            defaults.set(openLinksInBrowser, forKey: Keys.openLinksInBrowser)
        }
    }

    var reduceMotionEnabled: Bool {
        didSet {
            defaults.set(reduceMotionEnabled, forKey: Keys.reduceMotionEnabled)
        }
    }

    var backgroundRefreshEnabled: Bool {
        didSet {
            defaults.set(backgroundRefreshEnabled, forKey: Keys.backgroundRefreshEnabled)
        }
    }

    var breakingNewsEnabled: Bool {
        didSet {
            defaults.set(breakingNewsEnabled, forKey: Keys.breakingNewsEnabled)
        }
    }

    var freshnessDelayRawValue: String {
        didSet {
            defaults.set(freshnessDelayRawValue, forKey: Keys.freshnessDelayRawValue)
        }
    }

    var breakingAlertSensitivityRawValue: String {
        didSet {
            defaults.set(breakingAlertSensitivityRawValue, forKey: Keys.breakingAlertSensitivityRawValue)
        }
    }

    var quietHoursEnabled: Bool {
        didSet {
            defaults.set(quietHoursEnabled, forKey: Keys.quietHoursEnabled)
        }
    }

    var quietHoursStartMinutes: Int {
        didSet {
            defaults.set(quietHoursStartMinutes, forKey: Keys.quietHoursStartMinutes)
        }
    }

    var quietHoursEndMinutes: Int {
        didSet {
            defaults.set(quietHoursEndMinutes, forKey: Keys.quietHoursEndMinutes)
        }
    }

    var widgetHeadlineModeRawValue: String {
        didSet {
            defaults.set(widgetHeadlineModeRawValue, forKey: Keys.widgetHeadlineModeRawValue)
            sharedDefaults?.set(widgetHeadlineModeRawValue, forKey: Keys.widgetHeadlineModeRawValue)
        }
    }

    var allowedPublisherHostsText: String {
        didSet {
            defaults.set(allowedPublisherHostsText, forKey: Keys.allowedPublisherHostsText)
        }
    }

    var blockedPublisherHostsText: String {
        didSet {
            defaults.set(blockedPublisherHostsText, forKey: Keys.blockedPublisherHostsText)
        }
    }

    // MARK: iOS system accessibility settings (mirrored in by SystemAccessibilityBridge, never persisted)

    var systemReduceMotion = false
    var systemIncreasedContrast = false
    var systemDifferentiateWithoutColor = false
    var systemReduceTransparency = false
    var systemBoldText = false

    /// In-app toggle OR iOS Settings > Accessibility > Display & Text Size > Increase Contrast.
    var effectiveHighContrast: Bool { highContrastEnabled || systemIncreasedContrast }

    /// In-app toggle OR iOS Settings > Accessibility > Motion > Reduce Motion.
    var effectiveReduceMotion: Bool { reduceMotionEnabled || systemReduceMotion }

    /// Status shapes/labels beside color-coded indicators: iOS "Differentiate Without Color" or high contrast.
    var needsNonColorCues: Bool { systemDifferentiateWithoutColor || effectiveHighContrast }

    private let defaults: UserDefaults
    private let sharedDefaults: UserDefaults?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.sharedDefaults = UserDefaults(suiteName: "group.Me.SignalDeck.shared")

        let rawViewStyle = defaults.string(forKey: Keys.viewStyle)
        self.viewStyle = AppViewStyle(rawValue: rawViewStyle ?? "") ?? .classic
        let rawTextSize = defaults.string(forKey: Keys.textSizeOption)
        self.textSizeOption = AppTextSizeOption(rawValue: rawTextSize ?? "") ?? .system
        self.highContrastEnabled = defaults.bool(forKey: Keys.highContrastEnabled)
        self.openLinksInBrowser = defaults.bool(forKey: Keys.openLinksInBrowser)
        self.reduceMotionEnabled = defaults.bool(forKey: Keys.reduceMotionEnabled)
        if defaults.object(forKey: Keys.backgroundRefreshEnabled) == nil {
            self.backgroundRefreshEnabled = true
        } else {
            self.backgroundRefreshEnabled = defaults.bool(forKey: Keys.backgroundRefreshEnabled)
        }
        self.breakingNewsEnabled = defaults.bool(forKey: Keys.breakingNewsEnabled)
        self.freshnessDelayRawValue = defaults.string(forKey: Keys.freshnessDelayRawValue) ?? FreshnessDelayOption.none.rawValue
        self.breakingAlertSensitivityRawValue = defaults.string(forKey: Keys.breakingAlertSensitivityRawValue) ?? BreakingAlertSensitivity.standard.rawValue
        self.quietHoursEnabled = defaults.bool(forKey: Keys.quietHoursEnabled)
        self.quietHoursStartMinutes = defaults.object(forKey: Keys.quietHoursStartMinutes) as? Int ?? 22 * 60
        self.quietHoursEndMinutes = defaults.object(forKey: Keys.quietHoursEndMinutes) as? Int ?? 6 * 60
        let widgetModeValue = defaults.string(forKey: Keys.widgetHeadlineModeRawValue) ?? WidgetHeadlineMode.topHeadlines.rawValue
        self.widgetHeadlineModeRawValue = widgetModeValue
        self.allowedPublisherHostsText = defaults.string(forKey: Keys.allowedPublisherHostsText) ?? """
        riverheadlocal.com,
        suffolktimes.timesreview.com,
        newsday.com,
        northforksun.com
        """
        self.blockedPublisherHostsText = defaults.string(forKey: Keys.blockedPublisherHostsText) ?? "eastendlocal.com"
        sharedDefaults?.set(widgetModeValue, forKey: Keys.widgetHeadlineModeRawValue)
    }

    var dynamicTypeOverride: DynamicTypeSize? {
        textSizeOption.dynamicTypeSize
    }

    var readerBodyPointSize: Int {
        textSizeOption.readerBodyPointSize
    }

    var freshnessDelay: FreshnessDelayOption {
        get { FreshnessDelayOption(rawValue: freshnessDelayRawValue) ?? .none }
        set { freshnessDelayRawValue = newValue.rawValue }
    }

    var breakingAlertSensitivity: BreakingAlertSensitivity {
        get { BreakingAlertSensitivity(rawValue: breakingAlertSensitivityRawValue) ?? .standard }
        set { breakingAlertSensitivityRawValue = newValue.rawValue }
    }

    var widgetHeadlineMode: WidgetHeadlineMode {
        get { WidgetHeadlineMode(rawValue: widgetHeadlineModeRawValue) ?? .topHeadlines }
        set { widgetHeadlineModeRawValue = newValue.rawValue }
    }

    var allowedPublisherHosts: [String] {
        Self.normalizedHosts(from: allowedPublisherHostsText)
    }

    var blockedPublisherHosts: [String] {
        Array(Set(Self.normalizedHosts(from: blockedPublisherHostsText)).union(Self.requiredBlockedHosts)).sorted()
    }

    func resetAccessibilitySettings() {
        textSizeOption = .system
        highContrastEnabled = false
        reduceMotionEnabled = false
    }

    private enum Keys {
        static let viewStyle = "app_view_style"
        static let textSizeOption = "app_text_size_option"
        static let highContrastEnabled = "app_high_contrast_enabled"
        static let openLinksInBrowser = "app_open_links_in_browser"
        static let reduceMotionEnabled = "app_reduce_motion_enabled"
        static let backgroundRefreshEnabled = "app_background_refresh_enabled"
        static let breakingNewsEnabled = "app_breaking_news_enabled"
        static let freshnessDelayRawValue = "app_freshness_delay_raw_value"
        static let breakingAlertSensitivityRawValue = "app_breaking_alert_sensitivity"
        static let quietHoursEnabled = "app_quiet_hours_enabled"
        static let quietHoursStartMinutes = "app_quiet_hours_start_minutes"
        static let quietHoursEndMinutes = "app_quiet_hours_end_minutes"
        static let widgetHeadlineModeRawValue = "app_widget_headline_mode"
        static let allowedPublisherHostsText = "app_allowed_publisher_hosts_text"
        static let blockedPublisherHostsText = "app_blocked_publisher_hosts_text"
    }

    private static func normalizedHosts(from text: String) -> [String] {
        text
            .components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                    .replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
            }
            .filter { !$0.isEmpty }
    }
}
