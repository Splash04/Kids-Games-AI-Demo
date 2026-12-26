//
//  ParentControlsView+Insights.swift
//  KidsGamesApp
//
//  Entry link in ParentControlsView for opt-in anonymous parent insights (KG-122).
//  Already behind PINGateView; never appears in child-facing screens.
//

import SwiftUI

extension ParentControlsView {
    var parentInsightsSection: some View {
        Section("parent.insights.title") {
            NavigationLink {
                ParentInsightsView()
            } label: {
                HStack {
                    Label("parent.insights.manage", systemImage: "chart.bar.fill")
                    Spacer()
                    Text(services.parentInsights.isEnabled ? "parent.insights.state.on" : "parent.insights.state.off")
                        .foregroundStyle(Color.kgText.opacity(0.7))
                }
            }
            .accessibilityIdentifier("parent.insights.open")
        }
    }
}
