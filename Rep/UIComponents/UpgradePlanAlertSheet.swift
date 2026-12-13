//
//  UpgradePlanAlertSheet.swift
//  Rep
//
//  Created by alex haidar on 8/29/26.
//
import StoreKit
import SwiftUI



struct UpgradePlanAlertSheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject private var paymentStore: PaymentStore
    @Namespace private var billingSelection
    @State private var billingInterval: PaymentPricingCoordinator.BillingInterval = .monthly
    @State private var paymentError: String?
    @State private var isLoadingPrice = false
    @State private var isPurchasing = false
    @State private var isPurchasePending = false
    let onDismiss: () -> Void
    
    private var proProduct: Product? {
        guard let productID = PaymentPricingCoordinator.shared.fetchProductId(tier: .pro, interval: billingInterval) else {
            return nil
        }
        return paymentStore.products.first { $0.id == productID }
    }
    
    var body: some View {
        VStack {}
            .frame(width: 0, height: 0)
            .sheet(isPresented: $isPresented, onDismiss: onDismiss) {
                VStack(spacing: 0) {
                    closeButton
                    
                    ScrollView {
                        VStack(spacing: 20) {
                            introduction
                            billingPicker
                            featureComparison
                            purchaseOptions
                        }
                        .frame(maxWidth: 440)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity)
                    }
                }
                .foregroundStyle(Color.mmDark)
                .presentationBackground(Color.mmBackground)
                .task {
                    await loadPrice()
                }
                .onChange(of: paymentStore.hasPaidAccess) { _, hasPaidAccess in
                    if isPurchasePending && hasPaidAccess {
                        isPurchasePending = false
                        isPresented = false
                    }
                }
                .alert("Purchase unavailable", isPresented: Binding(
                    get: { paymentError != nil },
                    set: { if !$0 { paymentError = nil } }
                )) {
                    Button("OK") { paymentError = nil }
                } message: {
                    Text(paymentError ?? "Please try again.")
                }
            }
    }
    
    private var closeButton: some View {
        Button {
            isPresented = false
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .glassEffect()
                .padding()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .frame(maxWidth: 440, alignment: .trailing)
    }
    
    private var introduction: some View {
        VStack(spacing: 10) {
            ZStack {
                featureIcon(Image("openaiLogo"))
                    .rotationEffect(.degrees(-2))
                    .offset(x: -39, y: 7)
                
                featureIcon(Image("mcp-icon"))
                    .rotationEffect(.degrees(2))
                    .offset(x: 39, y: 7)
                
                featureIcon(Image(systemName: "waveform"))
            }
            .frame(width: 240, height: 120)
            .accessibilityHidden(true)
            
            Text("Unlock more with Rep Pro")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            
            Text("Import notes from MCP and get more AI credits and transcription time.")
                .font(.subheadline)
                .foregroundStyle(Color.mmDark.opacity(0.8))
        }
        .multilineTextAlignment(.center)
    }
    
    private var billingPicker: some View {
        HStack(spacing: 0) {
            billingOption("Monthly", interval: .monthly)
            billingOption("Annual", interval: .annual)
        }
        .padding(4)
        .background(Color.mmDark.opacity(0.08), in: Capsule())
        .disabled(isPurchasing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Billing interval")
    }
    
    private func billingOption(_ title: LocalizedStringKey, interval: PaymentPricingCoordinator.BillingInterval) -> some View {
        let isSelected = billingInterval == interval
        
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                billingInterval = interval
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.mmDark.opacity(isSelected ? 1 : 0.65))
                .padding(.horizontal, 8)
            
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color.mmBackground)
                            .matchedGeometryEffect(id: "billingSelection", in: billingSelection)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private var featureComparison: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 24) {
            GridRow {
                Text("Features")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Free")
                Text("Pro")
                    .foregroundStyle(Color.intervalBlue)
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            
            featureRow("MCP imports", free: "1 total", pro: "Unlimited")
            featureRow("AI credits", free: "3 total", pro: "250 / month")
            featureRow("Transcription", free: "60 min total", pro: "Up to 4 hr / month")
            featureRow("Notion imports", free: "Unlimited", pro: "Unlimited")
            featureRow("Notion Auto Sync", free: "—", pro: "Included")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 24)
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.mmDark.opacity(0.12), lineWidth: 1)
        }
    }
    
    private func featureRow(_ title: String, free: String, pro: String) -> some View {
        GridRow {
            Text(title)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(free)
                .font(.footnote)
                .foregroundStyle(Color.mmDark.opacity(0.7))
            Text(pro)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.intervalBlue)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). Free: \(free == "—" ? "Not included" : free). Pro: \(pro).")
    }
    
    private var purchaseOptions: some View {
        VStack(spacing: 10) {
            if paymentStore.hasPaidAccess {
                Text("You already have Rep Pro benefits.")
                    .font(.subheadline.weight(.semibold))
            } else if isPurchasePending {
                Text("Purchase pending")
                    .font(.subheadline.weight(.semibold))
            } else {
                Button {
                    guard let product = proProduct else { return }
                    isPurchasing = true
                    Task { await purchasePro(productID: product.id) }
                } label: {
                    Group {
                        if isPurchasing {
                            ProgressView()
                                .tint(Color.mmBackground)
                                .accessibilityLabel("Purchasing Rep Pro")
                        } else if let product = proProduct {
                            Text("Upgrade for \(product.displayPrice)")
                                .font(.headline)
                        } else if isLoadingPrice {
                            ProgressView("Loading price")
                                .tint(Color.mmBackground)
                        } else {
                            Text("Price Unavailable")
                                .font(.headline)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.horizontal, 12)
                    .foregroundStyle(Color.mmBackground)
                    .background(Color.mmDark, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isPurchasing || proProduct == nil)
                .glassEffect(.clear)
                
                if proProduct != nil {
                    Text(billingInterval == .monthly ? "Auto-renews monthly. Cancel anytime." : "Auto-renews annually. Cancel anytime.")
                        .font(.footnote)
                        .foregroundStyle(Color.mmDark.opacity(0.7))
                } else if !isLoadingPrice {
                    Button("Retry") {
                        Task { await loadPrice(forceReload: true) }
                    }
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding(.top, 4)
    }
    
    
    @MainActor
    private func loadPrice(forceReload: Bool = false) async {
        guard !paymentStore.hasPaidAccess, proProduct == nil, !isLoadingPrice else { return }
        isLoadingPrice = true
        defer { isLoadingPrice = false }
        
        do {
            try await paymentStore.loadBillingProductsIfNeeded(forceReload: forceReload)
        } catch is CancellationError {
            return
        } catch {
            print("failed to load Rep Pro pricing", ErrorDesc.callsiteError, error)
        }
    }
    
    @MainActor
    private func purchasePro(productID: String) async {
        defer { isPurchasing = false }
        
        do {
            try await paymentStore.runPaymentFlow(productId: productID)
            if paymentStore.state == .ready && paymentStore.hasPaidAccess {
                isPresented = false
            } else if paymentStore.state == .pending {
                isPurchasePending = true
            }
        } catch {
            paymentError = error.localizedDescription
        }
    }
    
    private func featureIcon(_ image: Image) -> some View {
        image
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .frame(width: 34, height: 34)
            .foregroundStyle(Color.mmDark)
    }
}



#Preview {
    UpgradePlanAlertSheet(isPresented: .constant(true), onDismiss: {})
        .environmentObject(PaymentStore.shared)
}
