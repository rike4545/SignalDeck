import Foundation
import StoreKit
import SwiftUI

/// The one-time "Remove Ads" purchase (StoreKit 2). The product is a
/// non-consumable whose ID is `AdSupportConfig.removeAdsProductID`; create it
/// in App Store Connect before release, or the purchase button stays disabled.
@MainActor
@Observable
final class RemoveAdsStore {
    static let shared = RemoveAdsStore()

    private(set) var product: Product?
    private(set) var isAdFree: Bool
    private(set) var isPurchasing = false

    /// Cached so ads stay hidden on launch before StoreKit answers.
    private static let cacheKey = "removeAds.ownedCache.v1"
    private var updatesTask: Task<Void, Never>?

    private init() {
        isAdFree = UserDefaults.standard.bool(forKey: Self.cacheKey)
    }

    var displayPrice: String? { product?.displayPrice }

    /// Checks whether Remove Ads is owned. Ads wait for this at launch, so it
    /// leaves out the slower App Store product request in `loadProduct()`.
    func loadEntitlement() async {
        if updatesTask == nil {
            updatesTask = listenForUpdates()
        }
        await refreshEntitlement()
    }

    /// Loads the product, which supplies the price and enables the buy button.
    func loadProduct() async {
        do {
            product = try await Product.products(for: [AdSupportConfig.removeAdsProductID]).first
        } catch {
            print("Remove-ads product failed to load: \(error.localizedDescription)")
        }
    }

    func purchase() async {
        guard let product, !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            if case .success(let verification) = result,
               case .verified(let transaction) = verification {
                await transaction.finish()
                await refreshEntitlement()
            }
        } catch {
            print("Remove-ads purchase failed: \(error.localizedDescription)")
        }
    }

    /// Restores earlier purchases. App Review expects this for a non-consumable.
    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            print("Restore purchases failed: \(error.localizedDescription)")
        }
        await refreshEntitlement()
    }

    private func refreshEntitlement() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == AdSupportConfig.removeAdsProductID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        isAdFree = owned
        UserDefaults.standard.set(owned, forKey: Self.cacheKey)
    }

    /// Finishes transactions that arrive outside a purchase (another device,
    /// Ask to Buy, a refund) and keeps the entitlement current.
    private func listenForUpdates() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await self?.refreshEntitlement()
            }
        }
    }
}

/// Settings section: buy or restore Remove Ads.
@MainActor
struct RemoveAdsSettingsSection: View {
    private var store = RemoveAdsStore.shared

    var body: some View {
        Section {
            if store.isAdFree {
                Label("Ads removed. Thanks for supporting development!", systemImage: "checkmark.seal.fill")
            } else {
                Button(store.displayPrice.map { "Remove Ads – \($0)" } ?? "Remove Ads") {
                    Task { await store.purchase() }
                }
                .disabled(store.product == nil || store.isPurchasing)
            }
            Button("Restore Purchase") {
                Task { await store.restore() }
            }
            .disabled(store.isPurchasing)
        } header: {
            Text("Support Development")
        } footer: {
            if !store.isAdFree {
                Text("A one-time purchase removes all ads and helps fund updates.")
            }
        }
    }
}

@MainActor
private struct RemoveAdsSupportPromptsModifier: ViewModifier {
    private var store = RemoveAdsStore.shared

    func body(content: Content) -> some View {
        content.adSupportPrompts(
            isAdFree: store.isAdFree,
            price: store.displayPrice,
            isPurchasing: store.isPurchasing,
            purchase: { await store.purchase() },
            restore: { await store.restore() }
        )
    }
}

@MainActor
extension View {
    /// `adSupportPrompts` wired to `RemoveAdsStore.shared`.
    func removeAdsSupportPrompts() -> some View {
        modifier(RemoveAdsSupportPromptsModifier())
    }
}
