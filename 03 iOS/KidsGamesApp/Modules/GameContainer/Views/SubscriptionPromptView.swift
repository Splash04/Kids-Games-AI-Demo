//
//  SubscriptionPromptView.swift
//  KidsGamesApp
//
//  Feature 8 paywall, shown when a locked game is tapped. The child sees only what the game is and
//  "Not Now"; «Для взрослых» opens the parental gate (PINGateView, with the adult check when no PIN
//  exists yet, KG-094), and only behind it the plans with the names and prices the App Store gives
//  (KG-012), Restore, Manage Subscription, the Terms of Use and Privacy Policy links (KG-013) and the
//  purchase. Only a verified purchase unlocks, and the grid follows at once.
//

import StoreKit
import SwiftUI

struct SubscriptionPromptView: View {
    let requestedGame: GameID
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var products: [StoreProduct] = []
    @State private var loading = true
    @State private var busy = false
    @State private var notice: LocalizedStringKey?
    /// A grown-up asked for the plans: the parental gate comes first.
    @State private var showPlans = false
    @State private var managing = false

    var body: some View {
        Group {
            if showPlans {
                PINGateView { plansSheet }
            } else {
                childPrompt
            }
        }
        .presentationDetents([.medium, .large])
        .background(Color.kgBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("subscription.prompt")
    }

    /// What the child sees: no price, no purchase, only "Not Now" and the way to a grown-up.
    private var childPrompt: some View {
        VStack(spacing: DesignMetrics.spacing) {
            Text("subscription.title")
                .font(.title.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("subscription.message")
                .font(.body)
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
            Button("subscription.forParents") { showPlans = true }
                .buttonStyle(KGChunkyButtonStyle())
                .accessibilityIdentifier("subscription.forParents")
            textButton("subscription.notNow", identifier: "subscription.notNow") { dismiss() }
        }
        .padding(24)
    }

    /// Behind the parental gate only.
    private var plansSheet: some View {
        VStack(spacing: DesignMetrics.spacing) {
            Text("subscription.title")
                .font(.title.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text("subscription.message")
                .font(.body)
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)

            plans

            if let notice {
                Text(notice)
                    .font(.body)
                    .foregroundStyle(Color.kgText)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 4) {
                textButton("subscription.restore", identifier: "subscription.restore") { restore() }
                textButton("subscription.manage", identifier: "subscription.manage") { managing = true }
                textButton("subscription.notNow", identifier: "subscription.notNow") { dismiss() }
            }

            Text("subscription.legal")
                .font(.footnote)
                .foregroundStyle(Color.kgText.opacity(0.7))
                .multilineTextAlignment(.center)
            legalLinks
        }
        .padding(24)
        .task { await loadProducts() }
        .manageSubscriptionsSheet(isPresented: $managing)
    }

    /// Terms of Use always; the privacy policy once its page exists (StoreConfiguration).
    private var legalLinks: some View {
        ViewThatFits {
            HStack(spacing: 16) { legalLinkViews }
            VStack(spacing: 8) { legalLinkViews }
        }
        .font(.footnote.weight(.semibold))
        .tint(Color.kgText)
    }

    @ViewBuilder
    private var legalLinkViews: some View {
        if let terms = StoreConfiguration.termsOfUseURL {
            Link("subscription.terms", destination: terms) // conv:allow kids_link_behind_gate plansSheet is inside PINGateView
                .accessibilityIdentifier("subscription.terms")
        }
        if let privacy = StoreConfiguration.privacyPolicyURL {
            Link("subscription.privacy", destination: privacy) // conv:allow kids_link_behind_gate plansSheet is inside PINGateView
                .accessibilityIdentifier("subscription.privacy")
        }
    }

    @ViewBuilder
    private var plans: some View {
        if loading {
            ProgressView { Text("subscription.loading") }
        } else {
            VStack(spacing: 12) {
                ForEach(products) { product in
                    planButton(product)
                }
                if products.contains(where: \.offersFreeTrial) {
                    Text("subscription.trialIncluded")
                        .font(.footnote)
                        .foregroundStyle(Color.kgText)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    private func planButton(_ product: StoreProduct) -> some View {
        Button {
            buy(product)
        } label: {
            Text(verbatim: "\(product.displayName) — \(product.displayPrice)")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: DesignMetrics.cornerRadius).fill(Color.kgPrimary))
        }
        .buttonStyle(KGButtonStyle())
        .disabled(busy)
        .accessibilityIdentifier("subscription.plan.\(product.id)")
    }

    private func textButton(_ key: LocalizedStringKey, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(key)
                .font(.body)
                .foregroundStyle(Color.kgPrimary)
                .frame(minHeight: DesignMetrics.minTouchTarget)
        }
        .buttonStyle(KGButtonStyle())
        .disabled(busy)
        .accessibilityIdentifier(identifier)
    }

    private func loadProducts() async {
        defer { loading = false }
        do {
            products = try await services.subscription.products()
            if products.isEmpty { notice = "subscription.failed" }
        } catch {
            notice = "subscription.failed"
        }
    }

    private func buy(_ product: StoreProduct) {
        busy = true
        notice = nil
        Task {
            defer { busy = false }
            switch await services.subscription.purchase(product.id) { // conv:allow kids_purchase_behind_gate inside PINGateView
            case .purchased:
                services.analytics.logEvent(
                    type: "subscription_purchased", gameID: requestedGame.rawValue, metadata: ["product": product.id])
                dismiss()
            case .pending:
                notice = "subscription.pending"
            case .cancelled:
                break
            case .unverified, .failed:
                notice = "subscription.failed"
            }
        }
    }

    private func restore() {
        busy = true
        notice = nil
        Task {
            defer { busy = false }
            do {
                try await services.subscription.restore()
                if services.subscription.canAccessGame(requestedGame) { dismiss() }
            } catch {
                notice = "subscription.failed"
            }
        }
    }
}
