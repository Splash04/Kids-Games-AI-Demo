//
//  ParentControlsView+Subscription.swift
//  KidsGamesApp
//
//  The parent area's «Подписка» section (KG-013): what the subscription is now, Manage Subscription
//  (StoreKit's own sheet) and Restore Purchases. Already behind the PIN. Contract:
//  .okf/features/subscription.md.
//

import StoreKit
import SwiftUI

extension ParentControlsView {
    var subscriptionSection: some View {
        Section("parent.subscription") {
            Label(subscriptionStatusKey, systemImage: "star.circle.fill")
                .accessibilityIdentifier("parent.subscription.status")
            Button("subscription.manage") { managingSubscription = true }
                .accessibilityIdentifier("parent.subscription.manage")
            Button("subscription.restore") { restorePurchases() }
                .accessibilityIdentifier("parent.subscription.restore")
        }
        .manageSubscriptionsSheet(isPresented: $managingSubscription)
        .alert(Text("parent.subscription.restoreFailed"), isPresented: $subscriptionRestoreFailed) {
            Button("common.done", role: .cancel) {}
        }
    }

    private var subscriptionStatusKey: LocalizedStringKey {
        switch services.subscription.entitlement {
        case let .active(_, _, isTrial): isTrial ? "parent.subscription.trial" : "parent.subscription.active"
        case .grace: "parent.subscription.active"
        case .none: "parent.subscription.none"
        }
    }

    private func restorePurchases() {
        Task {
            do {
                try await services.subscription.restore()
            } catch {
                subscriptionRestoreFailed = true
            }
        }
    }
}
