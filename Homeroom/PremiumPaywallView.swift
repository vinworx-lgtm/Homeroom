import SwiftUI
import StoreKit

struct PremiumPaywallView: View {
    @Environment(PremiumStore.self) private var premium
    @Environment(\.dismiss) private var dismiss
    @State private var showingPaymentOptions = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.tint)
                        .padding(.top, 18)

                    Text("Homeroom Premium")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)

                    Text("One calm place for your school day, with deeper grade insights and helpful live updates.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)

                    DashboardPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            feature("Face ID app lock and secure sign-in persistence")
                            feature("Visual grade trends and grade-needed calculator")
                            feature("Custom themes and Stress-Free Mode")
                            feature("Unified action feed, widgets, and Live Activities")
                            feature("Smart What-If grade planning")
                        }
                    }

                    if premium.isLoading && premium.products.isEmpty {
                        ProgressView("Loading purchase options…")
                            .padding(.vertical, 12)
                    } else if premium.products.isEmpty {
                        Text("Purchase options are not available yet. Please try again later.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    } else {
                        Button {
                            showingPaymentOptions = true
                        } label: {
                            Label("Purchase", systemImage: "lock.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    LinearGradient(
                                        colors: [.purple, .blue],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    if let message = premium.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    Button("Restore Purchases") {
                        Task { await premium.restorePurchases() }
                    }
                    .disabled(premium.isPurchasing)

                    Text("Apple shows prices, billing periods, and renewal terms before you confirm. Manage or cancel subscriptions in your Apple account settings.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .navigationTitle("Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showingPaymentOptions) {
                PremiumCheckoutView()
            }
        }
        .task { await premium.refresh() }
    }

    private func feature(_ title: String) -> some View {
        Label(title, systemImage: "checkmark.circle.fill")
            .font(.subheadline)
            .labelStyle(.titleAndIcon)
    }
}

private struct PremiumCheckoutView: View {
    @Environment(PremiumStore.self) private var premium
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Choose your plan")
                        .font(.title2.bold())

                    Text("Select a plan to continue to Apple’s secure App Store purchase confirmation.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    ForEach(premium.products, id: \.id) { product in
                        Button {
                            Task {
                                await premium.purchase(product)
                                if premium.isPremium {
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(product.displayName)
                                        .font(.headline)
                                    Text(product.description)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 12)
                                Text(product.displayPrice)
                                    .font(.headline)
                                    .foregroundStyle(.tint)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(.purple.opacity(0.25), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(premium.isPurchasing)
                    }

                    if let message = premium.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Text("Payment methods and billing confirmation are handled by your Apple Account. Apple displays the available methods and final price before you approve.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding()
            }
            .scrollContentBackground(.hidden)
            .background { DashboardBackground() }
            .navigationTitle("Purchase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
