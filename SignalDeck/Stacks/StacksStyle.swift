//
//  StacksStyle.swift
//  SignalDeck
//
//  Card styling for the Stacks screens that follows SignalDeck themes and accessibility settings
//  (Increase Contrast, Reduce Transparency) instead of hard-coded materials and orange.
//

import SwiftUI
import Observation

struct StacksCardBackground: ViewModifier {
    @Environment(AppSettingsStore.self) private var appSettings
    var cornerRadius: CGFloat?

    func body(content: Content) -> some View {
        let highContrast = appSettings.effectiveHighContrast
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? BrandTheme.cardCornerRadius, style: .continuous)

        // Opaque surfaces (no materials), so Reduce Transparency and Increase Contrast need no special case.
        content
            .background { shape.fill(BrandTheme.cardFill(for: highContrast)) }
            .overlay { shape.stroke(BrandTheme.cardStroke(for: highContrast), lineWidth: 1) }
            .clipShape(shape)
            .shadow(
                color: BrandTheme.cardShadow(for: highContrast, reduceMotion: appSettings.effectiveReduceMotion),
                radius: 8, x: 0, y: 3
            )
    }
}

extension View {
    func stacksCard(cornerRadius: CGFloat? = nil) -> some View {
        modifier(StacksCardBackground(cornerRadius: cornerRadius))
    }

    /// Screen background that matches the rest of the app.
    func stacksScreenBackground(highContrast: Bool) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(BrandTheme.screenGradient(for: highContrast).ignoresSafeArea())
    }
}

/// Forms and grouped lists inside sheets and pushed screens: same backdrop as the main screens.
struct StacksFormBackground: ViewModifier {
    @Environment(AppSettingsStore.self) private var appSettings

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(BrandTheme.screenGradient(for: appSettings.effectiveHighContrast).ignoresSafeArea())
    }
}

extension View {
    func stacksFormBackground() -> some View {
        modifier(StacksFormBackground())
    }
}
