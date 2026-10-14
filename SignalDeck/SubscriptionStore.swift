// File Created and Coded by Bryan Carroll, Riverhead, NY.
// All rights reserved. Copyright 2026.

import SwiftUI
import StoreKit
import Observation

enum SubscriptionConfig {
    static let adFreeMonthlyProductID = "com.signaldeck.adfree.monthly"
    static let supportLocalJournalismMonthlyProductID = "com.signaldeck.supportlocaljournalism.monthly"
}

@MainActor
@Observable
final class SubscriptionStore {
    private(set) var adFreeProduct: Product?
    private(set) var supportProduct: Product?
    private(set) var hasAdFreeAccess = false
    private(set) var hasSupportSubscription = false
    var isLoadingProducts = false
    var isPurchasing = false
    var statusMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = observeTransactionUpdates()

        Task {
            await refresh()
        }
    }

    var hasAnySubscription: Bool {
        hasAdFreeAccess || hasSupportSubscription
    }

    var adFreePriceText: String {
        adFreeProduct?.displayPrice ?? "$3.99"
    }

    var supportPriceText: String {
        supportProduct?.displayPrice ?? "$8.00"
    }

    func refresh() async {
        await loadProducts()
        await refreshEntitlements()
    }

    func purchaseAdFree() async {
        if adFreeProduct == nil {
            await loadProducts()
        }

        guard let product = adFreeProduct else {
            statusMessage = L10n.tr("Subscription is not available yet.")
            return
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    statusMessage = L10n.tr("Purchase verification failed.")
                    return
                }
                await transaction.finish()
                await refreshEntitlements()
                statusMessage = L10n.tr("Ad-free access is now active.")
            case .pending:
                statusMessage = L10n.tr("Purchase is pending approval.")
            case .userCancelled:
                statusMessage = nil
            @unknown default:
                statusMessage = L10n.tr("Purchase could not be completed.")
            }
        } catch {
            statusMessage = L10n.tr("Purchase failed. Please try again.")
        }
    }

    func purchaseSupportLocalJournalism() async {
        if supportProduct == nil {
            await loadProducts()
        }

        guard let product = supportProduct else {
            statusMessage = L10n.tr("Subscription is not available yet.")
            return
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    statusMessage = L10n.tr("Purchase verification failed.")
                    return
                }
                await transaction.finish()
                await refreshEntitlements()
                statusMessage = L10n.tr("Support Local Journalism is now active.")
            case .pending:
                statusMessage = L10n.tr("Purchase is pending approval.")
            case .userCancelled:
                statusMessage = nil
            @unknown default:
                statusMessage = L10n.tr("Purchase could not be completed.")
            }
        } catch {
            statusMessage = L10n.tr("Purchase failed. Please try again.")
        }
    }

    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if hasAdFreeAccess {
                statusMessage = L10n.tr("Purchases restored.")
            } else {
                statusMessage = L10n.tr("No active subscription was found.")
            }
        } catch {
            statusMessage = L10n.tr("Restore failed. Please try again.")
        }
    }

    private func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        do {
            let products = try await Product.products(
                for: [
                    SubscriptionConfig.adFreeMonthlyProductID,
                    SubscriptionConfig.supportLocalJournalismMonthlyProductID
                ]
            )
            adFreeProduct = products.first(where: { $0.id == SubscriptionConfig.adFreeMonthlyProductID })
            supportProduct = products.first(where: { $0.id == SubscriptionConfig.supportLocalJournalismMonthlyProductID })
            if adFreeProduct == nil {
                statusMessage = L10n.tr("The ad-free subscription product is missing.")
            } else if supportProduct == nil {
                statusMessage = L10n.tr("The support subscription product is missing.")
            }
        } catch {
            statusMessage = L10n.tr("Could not load subscription pricing.")
        }
    }

    private func refreshEntitlements() async {
        var hasActiveAdFreeSubscription = false
        var hasActiveSupportSubscription = false

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.revocationDate == nil else { continue }
            guard !transaction.isUpgraded else { continue }

            let isActive: Bool
            if let expirationDate = transaction.expirationDate {
                isActive = expirationDate > .now
            } else {
                isActive = true
            }

            guard isActive else { continue }

            switch transaction.productID {
            case SubscriptionConfig.adFreeMonthlyProductID:
                hasActiveAdFreeSubscription = true
            case SubscriptionConfig.supportLocalJournalismMonthlyProductID:
                hasActiveSupportSubscription = true
            default:
                break
            }
        }

        hasAdFreeAccess = hasActiveAdFreeSubscription || hasActiveSupportSubscription
        hasSupportSubscription = hasActiveSupportSubscription
    }

    private func observeTransactionUpdates() -> Task<Void, Never> {
        Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }

                if case .verified(let transaction) = result {
                    await transaction.finish()
                }

                await self.refreshEntitlements()
            }
        }
    }
}

struct SubscriptionSheetView: View {
    @Environment(SubscriptionStore.self) private var subscriptionStore
    @Environment(AppSettingsStore.self) private var appSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Go Ad-Free")
                            .font(BrandTheme.isNewsie ? .system(.largeTitle, design: .serif).weight(.bold) : .largeTitle.weight(.bold))
                        Text("Remove banner ads across headlines and article browsing.")
                            .font(BrandTheme.bodyFont())
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Label("No headline banner ads", systemImage: "checkmark.circle.fill")
                        Label("Cleaner article browsing", systemImage: "checkmark.circle.fill")
                        Label("Supports local journalism", systemImage: "checkmark.circle.fill")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BrandTheme.accentDark)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(subscriptionStore.adFreePriceText) / month")
                            .font(.title2.weight(.semibold))

                        if let product = subscriptionStore.adFreeProduct {
                            Text(product.displayName)
                                .font(BrandTheme.bodyFont())
                                .foregroundStyle(.secondary)
                        }

                        if subscriptionStore.hasAdFreeAccess {
                            Label("Ad-free access is active on this account.", systemImage: "checkmark.seal.fill")
                                .font(.subheadline)
                                .foregroundStyle(BrandTheme.accent)
                        }

                        if let statusMessage = subscriptionStore.statusMessage {
                            Text(statusMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                    .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                            .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Support Local Journalism")
                            .font(BrandTheme.titleFont())
                        Text("Help fund SignalDeck with a monthly contribution that also removes ads across the app.")
                            .font(BrandTheme.bodyFont())
                            .foregroundStyle(.secondary)

                        Text("\(subscriptionStore.supportPriceText) / month")
                            .font(.title2.weight(.semibold))

                        if let product = subscriptionStore.supportProduct {
                            Text(product.displayName)
                                .font(BrandTheme.bodyFont())
                                .foregroundStyle(.secondary)
                        }

                        if subscriptionStore.hasSupportSubscription {
                            Label("Support Local Journalism is active on this account.", systemImage: "heart.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(BrandTheme.accent)
                        }

                        Label("Includes ad-free access", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(BrandTheme.accentDark)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BrandTheme.cardSurface(for: appSettings.effectiveHighContrast))
                    .clipShape(RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: BrandTheme.prominentCardCornerRadius, style: .continuous)
                            .stroke(BrandTheme.border(for: appSettings.effectiveHighContrast), lineWidth: 1)
                    )

                    Button {
                        Task {
                            await subscriptionStore.purchaseAdFree()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if subscriptionStore.isPurchasing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text(subscriptionStore.hasAdFreeAccess ? "Ad-Free Active" : "Start Monthly Subscription")
                                    .font(BrandTheme.headlineFont())
                            }
                            Spacer()
                        }
                        .padding(.vertical, 14)
                        .background(subscriptionStore.hasAdFreeAccess ? BrandTheme.accentDark : BrandTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
                    }
                    .disabled(subscriptionStore.isPurchasing || subscriptionStore.hasAdFreeAccess || subscriptionStore.isLoadingProducts)

                    Button {
                        Task {
                            await subscriptionStore.purchaseSupportLocalJournalism()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if subscriptionStore.isPurchasing {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text(subscriptionStore.hasSupportSubscription ? "Support Plan Active" : "Start Support Subscription")
                                    .font(BrandTheme.headlineFont())
                            }
                            Spacer()
                        }
                        .padding(.vertical, 14)
                        .background(subscriptionStore.hasSupportSubscription ? BrandTheme.accentDark : BrandTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: BrandTheme.controlCornerRadius, style: .continuous))
                    }
                    .disabled(subscriptionStore.isPurchasing || subscriptionStore.hasSupportSubscription || subscriptionStore.isLoadingProducts)

                    Button("Restore Purchases") {
                        Task {
                            await subscriptionStore.restorePurchases()
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BrandTheme.accentDark)

                    Text("Product ID: \(SubscriptionConfig.adFreeMonthlyProductID)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Text("Support ID: \(SubscriptionConfig.supportLocalJournalismMonthlyProductID)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(20)
            }
            .background(BrandTheme.surface(for: appSettings.effectiveHighContrast))
            .navigationTitle("Ad-Free")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}
