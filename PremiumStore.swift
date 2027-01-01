import Foundation
import Observation
import StoreKit
import SwiftUI
import WidgetKit

@MainActor
@Observable
final class PremiumStore {
    static let productIDs = [
        "com.example.homeroom.premium.monthly",
        "com.example.homeroom.premium.yearly",
        "com.example.homeroom.premium.lifetime"
    ]
    private static let appGroup = "group.com.example.homeroom"

    var products: [Product] = []
    var isPremium = false
    var isLoading = true
    var isPurchasing = false
    var message: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task {
            await refresh()
            for await result in StoreKit.Transaction.updates {
                await process(result)
                await refreshEntitlements()
            }
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            products = try await Product.products(for: Self.productIDs)
                .sorted { $0.price < $1.price }
        } catch {
            message = "Premium options are unavailable right now. Try again later."
        }
        await refreshEntitlements()
    }

    func purchase(_ product: Product) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        message = nil
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                await process(result)
                await refreshEntitlements()
            case .pending:
                message = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                message = "The purchase result was not recognized."
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restorePurchases() async {
        isPurchasing = true
        message = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !isPremium { message = "No active Homeroom Premium purchase was found." }
        } catch {
            message = error.localizedDescription
        }
    }

    private func process(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = result else {
            message = "Apple could not verify this purchase."
            return
        }
        await transaction.finish()
    }

    private func refreshEntitlements() async {
        var entitled = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let expirationDate = transaction.expirationDate, expirationDate <= .now { continue }
            entitled = true
        }
        isPremium = entitled
        if !entitled { await AssignmentActivityManager.endAll() }
        UserDefaults(suiteName: Self.appGroup)?.set(entitled, forKey: "premiumEnabled")
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct PremiumFeatureCard: View {
    let title: String
    let detail: String
    @State private var showingPaywall = false

    var body: some View {
        Button { showingPaywall = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingPaywall) { PremiumPaywallView() }
    }
}
