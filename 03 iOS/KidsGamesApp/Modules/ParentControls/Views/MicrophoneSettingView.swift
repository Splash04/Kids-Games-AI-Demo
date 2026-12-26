//
//  MicrophoneSettingView.swift
//  KidsGamesApp
//
//  The parent area's microphone screen (KG-070), behind the PIN: what the microphone does, in plain
//  words, and the switch. Turning it on asks iOS for the record permission here and only here; a
//  refused permission keeps it off and says how to allow it in Settings. Rules:
//  .okf/architecture/privacy.md.
//

import SwiftUI
import UIKit

struct MicrophoneSettingView: View {
    let settings: MicrophoneSettingsService
    @Environment(\.openURL) private var openURL // conv:allow kids_link_behind_gate the parent area, behind the PIN
    @State private var asking = false
    @State private var saveFailed = false

    var body: some View {
        List {
            Section {
                Text("parent.microphone.explanation")
                    .font(.body)
                    .foregroundStyle(Color.kgText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Toggle(isOn: Binding(get: { settings.isAllowed }, set: { change(to: $0) })) {
                    Label("parent.microphone", systemImage: "mic.fill")
                }
                .disabled(asking)
                .accessibilityIdentifier("microphone.toggle")
            } footer: {
                if settings.permissionStatus == .denied {
                    deniedNote
                } else if saveFailed {
                    Text("parent.microphone.saveFailed")
                        .foregroundStyle(Color.kgText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .navigationTitle(Text("parent.microphone"))
        .onAppear { settings.reconcile() }
    }

    private var deniedNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("parent.microphone.denied")
                .foregroundStyle(Color.kgText)
                .fixedSize(horizontal: false, vertical: true)
            Button("parent.microphone.openSettings") { openSettings() }
                .font(.body.weight(.semibold))
                .accessibilityIdentifier("microphone.openSettings")
        }
    }

    private func change(to on: Bool) {
        saveFailed = false
        guard on else {
            saveFailed = !settings.setEnabled(false)
            return
        }
        asking = true
        Task {
            saveFailed = await settings.turnOn() == .notSaved
            asking = false
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url) // conv:allow kids_link_behind_gate the parent area, behind the PIN
    }
}
