//
//  SensorySetupView.swift
//  KidsGamesApp
//
//  First-run parent setup for the sensory channels (KG-025). Shown once behind
//  the PIN gate, with the recommended values pre-selected; Done stores every
//  answer and opens the parent settings.
//

import SwiftUI

struct SensorySetupView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Row: Identifiable {
        let channel: SensoryChannel
        let titleKey: LocalizedStringKey
        let detailKey: LocalizedStringKey
        var id: SensoryChannel { channel }
    }

    private static let rows: [Row] = [
        Row(channel: .voice, titleKey: "parent.voice", detailKey: "parent.voice.detail"),
        Row(channel: .music, titleKey: "parent.music", detailKey: "parent.music.detail"),
        Row(channel: .effects, titleKey: "parent.soundEffects", detailKey: "parent.soundEffects.detail"),
        Row(channel: .haptics, titleKey: "parent.vibration", detailKey: "parent.vibration.detail")
    ]

    @State private var choices = Dictionary(
        uniqueKeysWithValues: SensoryChannel.allCases.map { ($0, SensoryFeedbackService.recommendedValue(for: $0)) }
    )

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Self.rows) { row in
                        toggle(for: row)
                    }
                } header: {
                    Text("parent.setup.intro")
                        .font(.body)
                        .foregroundStyle(Color.kgText)
                        .textCase(nil)
                        .padding(.bottom, 8)
                }

                Button {
                    services.sensoryFeedback.completeSetup(choices)
                } label: {
                    Text("common.done")
                        .frame(maxWidth: .infinity, minHeight: DesignMetrics.minTouchTarget)
                }
            }
            .navigationTitle(Text("parent.setup.title"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func toggle(for row: Row) -> some View {
        Toggle(isOn: Binding(
            get: { choices[row.channel] ?? false },
            set: { choices[row.channel] = $0 }
        )) {
            VStack(alignment: .leading, spacing: 4) {
                titleLayout {
                    Text(row.titleKey)
                        .foregroundStyle(Color.kgText)
                    if SensoryFeedbackService.recommendedValue(for: row.channel) {
                        recommendedTag
                    }
                }
                Text(row.detailKey)
                    .font(.subheadline)
                    .foregroundStyle(Color.kgText.opacity(0.7))
            }
            .padding(.vertical, 4)
        }
        .frame(minHeight: DesignMetrics.minTouchTarget)
    }

    /// The tag sits beside the title, or under it at accessibility text sizes so neither wraps mid-word.
    private var titleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
    }

    private var recommendedTag: some View {
        Text("parent.setup.recommended")
            .font(.caption.weight(.semibold))
            .fixedSize()
            .foregroundStyle(Color.kgText)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Color.kgSecondary.opacity(0.25), in: Capsule())
    }
}

#Preview {
    SensorySetupView()
        .environment(PreviewSupport.services())
}
