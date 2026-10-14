//
//  ToastHostModifier.swift
//  SignalDeck
//
//  Toast host. Accessibility: announced to VoiceOver, kind spoken (not just an icon), stays long
//  enough to read, tap to dismiss, and no movement when Reduce Motion is on.
//

import SwiftUI
import Observation

struct ToastHostModifier: ViewModifier {
    @Binding var toast: ToastMessage?
    @Environment(AppSettingsStore.self) private var appSettings

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast {
                    ToastBanner(toast: toast) { self.toast = nil }
                        .padding(.top, 10)
                        .padding(.horizontal, 12)
                        .transition(appSettings.effectiveReduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .zIndex(999)
                }
            }
            .animation(appSettings.effectiveReduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.9), value: toast?.id)
    }
}

extension View {
    func toast(_ toast: Binding<ToastMessage?>) -> some View {
        modifier(ToastHostModifier(toast: toast))
    }
}

private struct ToastBanner: View {
    let toast: ToastMessage
    let dismiss: () -> Void

    @Environment(AppSettingsStore.self) private var appSettings

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(toast.text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .stacksCard(cornerRadius: 14)
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kindLabel). \(toast.text)")
        .accessibilityHint("Double tap to dismiss")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Dismiss", dismiss)
    }

    private var iconName: String {
        switch toast.kind {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var tint: Color {
        switch toast.kind {
        case .success: return A11yColor.success
        case .warning: return A11yColor.warning
        case .error: return A11yColor.danger
        case .info: return .secondary
        }
    }

    private var kindLabel: String {
        switch toast.kind {
        case .success: return String(localized: "Success")
        case .warning: return String(localized: "Warning")
        case .error: return String(localized: "Error")
        case .info: return String(localized: "Notice")
        }
    }
}
