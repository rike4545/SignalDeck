// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI

enum BrandTheme {
    private struct Palette {
        let accent: Color
        let accentDark: Color
        let accentSoft: Color
        let border: Color
        let surface: Color
        let cardSurface: Color
        let chromeSurface: Color
        let warmTint: Color
        let coolTint: Color
        let heroHighlight: Color
        let shadowOpacity: Double
        let cardCornerRadius: CGFloat
    }

    @MainActor private static var currentStyle: AppViewStyle = .classic

    @MainActor static func apply(style: AppViewStyle) {
        currentStyle = style
    }

    @MainActor private static var palette: Palette {
        switch currentStyle {
        case .classic:
            Palette(
                accent: Color(hex: 0xE12025),
                accentDark: Color(lightHex: 0x8C2629, darkHex: 0xFF6B6F),
                accentSoft: Color(lightHex: 0xF5B8AE, darkHex: 0x5A2226),
                border: Color(lightHex: 0xDCCFC8, darkHex: 0x31353B),
                surface: Color(lightHex: 0xF4EFE9, darkHex: 0x0D0F12),
                cardSurface: Color(lightHex: 0xFFFDFC, darkHex: 0x15181C),
                chromeSurface: Color(lightHex: 0xFBF5F0, darkHex: 0x101216),
                warmTint: Color(lightHex: 0xF3DED6, darkHex: 0x3D2124),
                coolTint: Color(lightHex: 0xE6ECEF, darkHex: 0x182028),
                heroHighlight: Color(lightHex: 0xF05A4F, darkHex: 0xFF8E7D),
                shadowOpacity: 0.08,
                cardCornerRadius: 18
            )
        case .newsie:
            Palette(
                accent: Color(hex: 0x111111),
                accentDark: Color(lightHex: 0x2A2A2A, darkHex: 0xF2E8D8),
                accentSoft: Color(lightHex: 0xD6C4B0, darkHex: 0x4A433A),
                border: Color(lightHex: 0xD9D1C7, darkHex: 0x43413B),
                surface: Color(lightHex: 0xF7F1E8, darkHex: 0x111110),
                cardSurface: Color(lightHex: 0xFFFDFC, darkHex: 0x181716),
                chromeSurface: Color(lightHex: 0xF3EDE4, darkHex: 0x141413),
                warmTint: Color(lightHex: 0xEADDCB, darkHex: 0x332B24),
                coolTint: Color(lightHex: 0xEEE7DE, darkHex: 0x232220),
                heroHighlight: Color(lightHex: 0xD7C2A4, darkHex: 0x4A443D),
                shadowOpacity: 0.05,
                cardCornerRadius: 8
            )
        case .experimental:
            Palette(
                accent: Color(hex: 0x0C7C72),
                accentDark: Color(lightHex: 0x0A4F57, darkHex: 0x75E4D8),
                accentSoft: Color(lightHex: 0x9DE5DA, darkHex: 0x17463F),
                border: Color(lightHex: 0xC7DBD7, darkHex: 0x27403D),
                surface: Color(lightHex: 0xEEF7F5, darkHex: 0x081514),
                cardSurface: Color(lightHex: 0xFAFFFE, darkHex: 0x0F1C1B),
                chromeSurface: Color(lightHex: 0xE7F4F1, darkHex: 0x0C1716),
                warmTint: Color(lightHex: 0xDDF3EE, darkHex: 0x133431),
                coolTint: Color(lightHex: 0xD9ECF6, darkHex: 0x0F2430),
                heroHighlight: Color(lightHex: 0x58C8E9, darkHex: 0x2F7FA7),
                shadowOpacity: 0.11,
                cardCornerRadius: 24
            )
        }
    }

    @MainActor static var accent: Color { palette.accent }
    @MainActor static var accentDark: Color { palette.accentDark }
    @MainActor static var accentSoft: Color { palette.accentSoft }
    @MainActor static var border: Color { palette.border }
    @MainActor static var surface: Color { palette.surface }
    @MainActor static var cardSurface: Color { palette.cardSurface }
    @MainActor static var chromeSurface: Color { palette.chromeSurface }
    @MainActor static var warmTint: Color { palette.warmTint }
    @MainActor static var coolTint: Color { palette.coolTint }
    @MainActor static var isNewsie: Bool { currentStyle == .newsie }
    @MainActor static var isExperimental: Bool { currentStyle == .experimental }
    @MainActor static var cardCornerRadius: CGFloat { palette.cardCornerRadius }
    @MainActor static var compactCardCornerRadius: CGFloat {
        switch currentStyle {
        case .classic: 14
        case .newsie: 8
        case .experimental: 18
        }
    }
    @MainActor static var prominentCardCornerRadius: CGFloat {
        switch currentStyle {
        case .classic: 18
        case .newsie: 10
        case .experimental: 24
        }
    }
    @MainActor static var heroCornerRadius: CGFloat {
        switch currentStyle {
        case .classic: 22
        case .newsie: 10
        case .experimental: 28
        }
    }
    @MainActor static var controlCornerRadius: CGFloat {
        switch currentStyle {
        case .classic: 12
        case .newsie: 8
        case .experimental: 16
        }
    }
    @MainActor static var iconCornerRadius: CGFloat {
        switch currentStyle {
        case .classic: 10
        case .newsie: 8
        case .experimental: 14
        }
    }

    @MainActor static func headlineFont(weight: Font.Weight = .semibold) -> Font {
        isNewsie ? .system(.title3, design: .serif).weight(weight) : .headline.weight(weight)
    }

    @MainActor static func titleFont() -> Font {
        switch currentStyle {
        case .classic:
            .title3.weight(.bold)
        case .newsie:
            .system(.title2, design: .serif).weight(.bold)
        case .experimental:
            .title3.weight(.black)
        }
    }

    @MainActor static func bodyFont() -> Font {
        isNewsie ? .system(.body, design: .serif) : .subheadline
    }

    static func border(for highContrast: Bool) -> Color {
        highContrast ? .black.opacity(0.72) : border
    }

    static func surface(for highContrast: Bool) -> Color {
        highContrast ? Color(lightHex: 0xFFFFFF, darkHex: 0x000000) : surface
    }

    static func cardSurface(for highContrast: Bool) -> Color {
        highContrast ? Color(lightHex: 0xFFFFFF, darkHex: 0x000000) : cardSurface
    }

    static func chromeSurface(for highContrast: Bool) -> Color {
        highContrast ? Color(lightHex: 0xFFFFFF, darkHex: 0x000000) : chromeSurface
    }

    static func iconFill(for highContrast: Bool) -> Color {
        highContrast ? accent.opacity(0.18) : accent.opacity(0.10)
    }

    static func cardFill(for highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [cardSurface(for: true), cardSurface(for: true)]
                : [cardSurface, warmTint.opacity(0.18), coolTint.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func chromeFill(for highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [chromeSurface(for: true), chromeSurface(for: true)]
                : [chromeSurface, accentSoft.opacity(0.08)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func accentRibbon() -> LinearGradient {
        LinearGradient(
            colors: [accent, accentSoft, accentDark],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static func cardStroke(for highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [Color.black.opacity(0.4), Color.black.opacity(0.4)]
                : [accent.opacity(0.14), border.opacity(0.95)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func screenGradient(for highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [surface(for: true), surface(for: true)]
                : [surface, warmTint.opacity(0.45), coolTint.opacity(0.38)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func heroGradient(for highContrast: Bool) -> LinearGradient {
        LinearGradient(
            colors: highContrast
                ? [Color.black, accent]
                : [accentDark, accent, palette.heroHighlight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func cardShadow(for highContrast: Bool, reduceMotion: Bool) -> Color {
        (highContrast || reduceMotion) ? .clear : .black.opacity(palette.shadowOpacity)
    }
}

extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }

    init(lightHex: UInt32, darkHex: UInt32) {
        self.init(
            uiColor: UIColor { traitCollection in
                let hex = traitCollection.userInterfaceStyle == .dark ? darkHex : lightHex
                let red = CGFloat((hex >> 16) & 0xFF) / 255.0
                let green = CGFloat((hex >> 8) & 0xFF) / 255.0
                let blue = CGFloat(hex & 0xFF) / 255.0
                return UIColor(red: red, green: green, blue: blue, alpha: 1)
            }
        )
    }
}
