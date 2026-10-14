// Accessibility helpers shared by every SignalDeck screen.

import SwiftUI
import Observation
import UIKit

// MARK: - System settings bridge

/// Mirrors the iOS accessibility switches into `AppSettingsStore` so BrandTheme / cards honor
/// Increase Contrast, Reduce Motion, Differentiate Without Color, Reduce Transparency and Bold Text
/// in addition to the in-app toggles.
private struct SystemAccessibilityBridge: ViewModifier {
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        content
            .onChange(of: reduceMotion, initial: true) { _, value in appSettings.systemReduceMotion = value }
            .onChange(of: contrast, initial: true) { _, value in appSettings.systemIncreasedContrast = (value == .increased) }
            .onChange(of: differentiateWithoutColor, initial: true) { _, value in appSettings.systemDifferentiateWithoutColor = value }
            .onChange(of: reduceTransparency, initial: true) { _, value in appSettings.systemReduceTransparency = value }
            .onChange(of: legibilityWeight, initial: true) { _, value in appSettings.systemBoldText = (value == .bold) }
    }
}

extension View {
    /// Apply once, near the app root.
    func followsSystemAccessibility() -> some View {
        modifier(SystemAccessibilityBridge())
    }

    /// Animation that collapses to none when the user (or iOS) asked for reduced motion.
    func motionSafeAnimation<V: Equatable>(_ animation: Animation?, value: V, reduceMotion: Bool) -> some View {
        self.animation(reduceMotion ? nil : animation, value: value)
    }

    /// Makes a small control meet the 44x44 pt minimum touch target without changing its look.
    func minimumTapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

// MARK: - Announcements

enum A11y {
    /// Spoken by VoiceOver (and shown by Switch Control / Voice Control captions); silent otherwise.
    static func announce(_ message: String) {
        guard !message.isEmpty else { return }
        AccessibilityNotification.Announcement(message).post()
    }

    static var isVoiceOverRunning: Bool { UIAccessibility.isVoiceOverRunning }

    /// How long transient messages (toasts) stay on screen. WCAG 2.2.1 / 2.2.2: don't vanish before they can be read.
    static func dwellTime(for message: String) -> TimeInterval {
        let readingSeconds = Double(message.count) / 12.0
        let base = max(4.0, readingSeconds + 2.0)
        return isVoiceOverRunning ? max(base, 8.0) : base
    }
}

// MARK: - Layout that adapts to accessibility text sizes

/// Horizontal at regular sizes, vertical at accessibility sizes, so labels never get squeezed or truncated.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let horizontalAlignment: VerticalAlignment
    private let verticalAlignment: HorizontalAlignment
    private let spacing: CGFloat
    private let content: Content

    init(
        horizontalAlignment: VerticalAlignment = .firstTextBaseline,
        verticalAlignment: HorizontalAlignment = .leading,
        spacing: CGFloat = 8,
        @ViewBuilder content: () -> Content
    ) {
        self.horizontalAlignment = horizontalAlignment
        self.verticalAlignment = verticalAlignment
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: verticalAlignment, spacing: spacing) { content }
        } else {
            HStack(alignment: horizontalAlignment, spacing: spacing) { content }
        }
    }
}

// MARK: - Status badges that don't rely on color

/// Read / saved / health status shown as icon + text (not color alone).
struct StatusBadge: View {
    let text: LocalizedStringKey
    let systemImage: String
    var tint: Color = .secondary

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Contrast-safe status colors

enum A11yColor {
    /// Orange body text on white is ~2.2:1. These are >= 4.5:1 on light and dark surfaces.
    static let warning = Color(lightHex: 0x9A4A00, darkHex: 0xFFB454)
    static let danger = Color(lightHex: 0xB3261E, darkHex: 0xFF8A80)
    static let success = Color(lightHex: 0x1B6E3A, darkHex: 0x7BE0A0)
}
