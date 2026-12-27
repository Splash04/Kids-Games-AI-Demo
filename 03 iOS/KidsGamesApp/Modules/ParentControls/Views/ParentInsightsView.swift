//
//  ParentInsightsView.swift
//  KidsGamesApp
//
//  Parent-only screen for opt-in anonymous weekly binned insights (KG-122).
//  Explains exactly what is sent; never shown in child-facing UI.
//

import SwiftUI

struct ParentInsightsView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let insights = services.parentInsights
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { insights.isEnabled },
                    set: { enabled in
                        insights.setEnabled(enabled)
                        if enabled {
                            insights.scheduleRefreshIfEnabled()
                        }
                    }
                )) {
                    Text("parent.insights.toggle")
                }
                .accessibilityIdentifier("parent.insights.toggle")
            } footer: {
                Text("parent.insights.explanation")
            }

            if insights.isEnabled {
                Section("parent.insights.results.title") {
                    resultsContent(for: insights.state)
                }
                .accessibilityIdentifier("parent.insights.card")

                Section {
                    Button {
                        insights.scheduleRefreshIfEnabled()
                    } label: {
                        Label("parent.insights.refresh", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity, minHeight: DesignMetrics.minTouchTarget, alignment: .leading)
                    }
                    .disabled(insights.state == .loading)
                }
            }
        }
        .navigationTitle(Text("parent.insights.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if insights.isEnabled {
                insights.scheduleRefreshIfEnabled()
            }
        }
    }

    @ViewBuilder
    private func resultsContent(for state: ParentInsightsState) -> some View {
        switch state {
        case .disabled, .idle:
            Label("parent.insights.waiting", systemImage: "clock")
                .foregroundStyle(Color.kgText.opacity(0.75))
        case .loading:
            HStack(spacing: 12) {
                ProgressView()
                Text("parent.insights.loading")
                    .foregroundStyle(Color.kgText.opacity(0.75))
            }
        case .unavailable:
            Label("parent.insights.unavailable", systemImage: "wifi.slash")
                .foregroundStyle(Color.kgText.opacity(0.75))
                .accessibilityIdentifier("parent.insights.unavailable")
        case let .loaded(snapshot):
            bandRow(
                title: "parent.insights.metric.activeDays",
                result: snapshot.activeDays
            )
            bandRow(
                title: "parent.insights.metric.findAPairLevels",
                result: snapshot.findAPairLevels
            )
            Text(verbatim: snapshot.week)
                .font(.footnote)
                .foregroundStyle(Color.kgText.opacity(0.6))
        }
    }

    private func bandRow(title: LocalizedStringKey, result: InsightBandResult) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(LocalizedStringKey(result.localizationKey))
                    .font(.subheadline)
                    .foregroundStyle(Color.kgText.opacity(0.8))
            }
        } icon: {
            Image(systemName: result.systemImage)
                .foregroundStyle(Color.kgPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}
