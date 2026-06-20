//
//  ToastHostModifier.swift
//  SignalDeck
//

import SwiftUI

struct ToastHostModifier: ViewModifier {
    @Binding var toast: ToastMessage?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast {
                    ToastBanner(toast: toast)
                        .padding(.top, 10)
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(999)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: toast?.id)
    }
}

extension View {
    func toast(_ toast: Binding<ToastMessage?>) -> some View {
        modifier(ToastHostModifier(toast: toast))
    }
}

private struct ToastBanner: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName(for: toast))
                .font(.subheadline.weight(.semibold))

            Text(toast.text)
                .font(.subheadline)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.separator.opacity(0.5))
        )
    }

    // Works with either ToastKind or any enum named similarly, without ToastMessage.Kind.
    private func iconName(for toast: ToastMessage) -> String {
        let kindName = String(describing: toast.kind).lowercased()
        if kindName.contains("success") { return "checkmark.circle.fill" }
        if kindName.contains("warning") { return "exclamationmark.triangle.fill" }
        if kindName.contains("error") { return "xmark.octagon.fill" }
        return "info.circle.fill"
    }
}
