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
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        let highContrast = appSettings.effectiveHighContrast
        let solid = highContrast || appSettings.systemReduceTransparency
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                if solid {
                    shape.fill(BrandTheme.cardSurface(for: highContrast))
                } else {
                    shape.fill(.ultraThinMaterial)
                }
            }
            .overlay {
                shape.stroke(BrandTheme.border(for: highContrast), lineWidth: highContrast ? 1.5 : 0.5)
            }
            .clipShape(shape)
    }
}

extension View {
    func stacksCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(StacksCardBackground(cornerRadius: cornerRadius))
    }

    /// Screen background that matches the rest of the app.
    func stacksScreenBackground(highContrast: Bool) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(BrandTheme.surface(for: highContrast))
    }
}
