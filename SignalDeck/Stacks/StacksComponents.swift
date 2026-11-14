//
//  StacksComponents.swift
//  SignalDeck
//
//  Visual building blocks for the Stacks screens, built on BrandTheme so they follow the selected
//  look (Flagship / Ledger / Signal), Increase Contrast, and Reduce Motion like the rest of the app.
//
//  - StacksHeroCard      masthead with date, daypart, headline numbers and the refresh action
//  - SourceDots          overlapping initials, one per outlet covering a story
//  - StackLayersBackground  the "pile of cards" cue behind multi-source stacks
//  - StacksEmptyState    friendly first-run / empty screens
//

import SwiftUI
import Observation

// MARK: - Source dots

/// Overlapping circles with each outlet's initial: a quick read on *who* is covering a story.
/// Colors come from a fixed palette (white initials are at least 5.7:1 on every swatch) and the letter
/// carries the identity too, so nothing depends on color alone. Hidden from VoiceOver; the parent row
/// announces the source count and names.
struct SourceDots: View {
    let names: [String]
    var maxVisible = 4

    @Environment(AppSettingsStore.self) private var appSettings
    @ScaledMetric(relativeTo: .caption) private var diameter: CGFloat = 24

    private static let palette: [Color] = [
        Color(hex: 0x1F5FBF), // blue
        Color(hex: 0x7040B8), // violet
        Color(hex: 0xA8420A), // rust
        Color(hex: 0x0B6E4F), // green
        Color(hex: 0xA02E6B), // magenta
        Color(hex: 0x0B6F86), // teal
        Color(hex: 0x6B5B00), // olive
        Color(hex: 0x4A5A78)  // slate
    ]

    /// Stable across launches (Swift's `hashValue` is randomized per process, so don't use it).
    private static func paletteIndex(for name: String) -> Int {
        var hash: UInt32 = 5381
        for byte in name.lowercased().utf8 {
            hash = (hash &* 33) &+ UInt32(byte)
        }
        return Int(hash % UInt32(palette.count))
    }

    static func color(for name: String) -> Color {
        palette[paletteIndex(for: name)]
    }

    /// Colors for the outlets of one stack, in order. Two outlets that hash to the same swatch would be
    /// indistinguishable side by side, so a repeat moves to the next free swatch. Deterministic for a
    /// given list of names.
    static func colors(for names: [String]) -> [Color] {
        var used = Set<Int>()
        return names.map { name in
            var index = paletteIndex(for: name)
            var attempts = 0
            while used.contains(index), attempts < palette.count {
                index = (index + 1) % palette.count
                attempts += 1
            }
            used.insert(index)
            return palette[index]
        }
    }

    static func initial(of name: String) -> String {
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("the ") { trimmed = String(trimmed.dropFirst(4)) }
        guard let first = trimmed.first(where: { $0.isLetter || $0.isNumber }) else { return "•" }
        return String(first).uppercased()
    }

    var body: some View {
        let shown = Array(names.prefix(maxVisible))
        let colors = Self.colors(for: shown)
        let extra = names.count - shown.count
        let ring = BrandTheme.cardSurface(for: appSettings.effectiveHighContrast)

        HStack(spacing: -diameter * 0.28) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, name in
                Text(Self.initial(of: name))
                    .font(.system(size: diameter * 0.46, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: diameter, height: diameter)
                    .background(colors[index], in: Circle())
                    .overlay(Circle().stroke(ring, lineWidth: 2))
            }

            if extra > 0 {
                Text("+\(extra)")
                    .font(.system(size: diameter * 0.4, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .frame(width: diameter, height: diameter)
                    .background(BrandTheme.iconFill(for: appSettings.effectiveHighContrast), in: Circle())
                    .overlay(Circle().stroke(ring, lineWidth: 2))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Stack layers

/// A couple of card edges peeking out below a stack, so a story covered by several outlets *looks*
/// like a pile. Purely decorative.
struct StackLayersBackground: View {
    /// 0 for a single story, up to 2 for a pile.
    let layers: Int

    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        if layers > 0 {
            let highContrast = appSettings.effectiveHighContrast
            let radius = BrandTheme.cardCornerRadius

            ZStack {
                ForEach(Array((1...layers).reversed()), id: \.self) { depth in
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(BrandTheme.cardSurface(for: highContrast))
                        .overlay(
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .stroke(BrandTheme.border(for: highContrast), lineWidth: 1)
                        )
                        .padding(.horizontal, CGFloat(depth) * 12)
                        .offset(y: CGFloat(depth) * 7)
                        .opacity(1 - Double(depth) * 0.12)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Hero card

struct StacksHeroCard: View {
    let enabledSources: Int
    let unread: Int
    let saved: Int
    let lastRefresh: String
    let isRefreshing: Bool
    let canRefresh: Bool
    let summary: String?
    let error: String?
    let onRefresh: () -> Void

    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isNewsie: Bool { BrandTheme.isNewsie }
    private var highContrast: Bool { appSettings.effectiveHighContrast }

    // Foregrounds: white on the accent surface (>= 4.7:1 for every look), plain text on the Ledger paper card.
    private var primaryText: Color { isNewsie && !highContrast ? .primary : .white }
    private var secondaryText: Color { isNewsie && !highContrast ? .secondary : .white.opacity(0.88) }
    private var tileFill: Color { isNewsie && !highContrast ? BrandTheme.iconFill(for: false) : .white.opacity(0.16) }

    private var dateText: String {
        Date.now.formatted(date: .abbreviated, time: .omitted).uppercased()
    }

    private var daypart: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return String(localized: "Morning Desk")
        case 12..<17: return String(localized: "Afternoon Desk")
        case 17..<22: return String(localized: "Evening Desk")
        default: return String(localized: "Late Desk")
        }
    }

    private var titleFont: Font {
        switch appSettings.viewStyle {
        case .classic: return .title.weight(.heavy)
        case .newsie: return .system(.largeTitle, design: .serif).weight(.bold)
        case .experimental: return .largeTitle.weight(.black)
        }
    }

    private var headline: String {
        if enabledSources == 0 { return String(localized: "Add a source to get started.") }
        if unread == 0 { return String(localized: "You're all caught up.") }
        return String(localized: "\(unread) unread from \(enabledSources) sources")
    }

    @ViewBuilder
    private var heroSurface: some View {
        if highContrast {
            Color.black
        } else if isNewsie {
            BrandTheme.cardFill(for: false)
        } else {
            ZStack {
                BrandTheme.accent
                LinearGradient(
                    colors: [.black.opacity(0.30), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [.white.opacity(0.18), .clear],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 200
                )
                HeroBackdropShapes()
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(horizontalAlignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SIGNALDECK")
                        .font(.caption.weight(.black))
                        .tracking(1.5)
                    Text(dateText)
                        .font(.caption2.weight(.semibold))
                        .opacity(0.9)
                }
                .foregroundStyle(primaryText)

                Spacer(minLength: 0)

                Text(daypart)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(tileFill, in: Capsule())
                    .foregroundStyle(primaryText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Your stacks")
                    .font(titleFont)
                    .foregroundStyle(primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(headline)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], alignment: .leading, spacing: 10) {
                HeroStat(value: "\(unread)", label: "Unread", foreground: primaryText, fill: tileFill)
                HeroStat(value: "\(saved)", label: "Saved", foreground: primaryText, fill: tileFill)
                HeroStat(value: "\(enabledSources)", label: "Sources", foreground: primaryText, fill: tileFill)
            }

            AdaptiveStack(horizontalAlignment: .center, spacing: 12) {
                Button(action: onRefresh) {
                    HStack(spacing: 8) {
                        if isRefreshing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .accessibilityHidden(true)
                        }
                        Text(isRefreshing ? "Refreshing…" : "Refresh")
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(buttonFill, in: Capsule())
                    .foregroundStyle(buttonText)
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing || !canRefresh)
                .opacity((isRefreshing || !canRefresh) ? 0.6 : 1)
                .accessibilityHint("Fetches the latest headlines from your sources")

                Text(lastRefresh.isEmpty ? String(localized: "Not refreshed yet") : String(localized: "Updated \(lastRefresh)"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(secondaryText)
            }

            if let summary {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(secondaryText)
            }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isNewsie && !highContrast ? A11yColor.warning : .white)
            }
        }
        .padding(dynamicTypeSize.isAccessibilitySize ? 16 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(heroSurface)
        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.heroCornerRadius, style: .continuous))
        .overlay(alignment: .topLeading) {
            Capsule()
                .fill(isNewsie && !highContrast ? AnyShapeStyle(BrandTheme.accentRibbon()) : AnyShapeStyle(Color.white.opacity(0.55)))
                .frame(width: 64, height: 5)
                .padding(.top, 10)
                .padding(.leading, 20)
                .accessibilityHidden(true)
        }
        .overlay(
            RoundedRectangle(cornerRadius: BrandTheme.heroCornerRadius, style: .continuous)
                .stroke(BrandTheme.cardStroke(for: highContrast), lineWidth: isNewsie || highContrast ? 1 : 0)
        )
        .shadow(color: BrandTheme.cardShadow(for: highContrast, reduceMotion: appSettings.effectiveReduceMotion), radius: 14, x: 0, y: 6)
    }

    private var buttonFill: Color {
        isNewsie && !highContrast ? BrandTheme.accent : .white
    }

    private var buttonText: Color {
        isNewsie && !highContrast ? .white : (highContrast ? .black : BrandTheme.accent)
    }
}

private struct HeroStat: View {
    let value: String
    let label: LocalizedStringKey
    let foreground: Color
    let fill: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .opacity(0.9)
        }
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, minHeight: 56)
        .padding(.vertical, 6)
        .background(fill, in: RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(value)
    }
}

// MARK: - Empty state

struct StacksEmptyState: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var badgeSize: CGFloat = 88

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(BrandTheme.accent.opacity(0.12))
                    .frame(width: badgeSize, height: badgeSize)
                Circle()
                    .stroke(BrandTheme.accent.opacity(0.25), lineWidth: 1)
                    .frame(width: badgeSize * 1.25, height: badgeSize * 1.25)
                Image(systemName: systemImage)
                    .font(.system(size: glyphSize, weight: .semibold))
                    .foregroundStyle(BrandTheme.accent)
            }
            .frame(height: badgeSize * 1.25)
            .accessibilityHidden(true)

            Text(title)
                .font(BrandTheme.titleFont())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(BrandTheme.bodyFont())
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

// MARK: - Previews

#Preview("Source dots") {
    VStack(alignment: .leading, spacing: 16) {
        SourceDots(names: ["RiverheadLOCAL"])
        SourceDots(names: ["RiverheadLOCAL", "The Suffolk Times", "Newsday"])
        SourceDots(names: ["A", "B", "C", "D", "E", "F"])
    }
    .padding()
    .environment(AppSettingsStore())
}

#Preview("Empty state") {
    StacksEmptyState(
        systemImage: "tray",
        title: "No sources yet",
        message: "Add a source to start building your SignalDeck feed."
    )
    .padding()
    .environment(AppSettingsStore())
}
