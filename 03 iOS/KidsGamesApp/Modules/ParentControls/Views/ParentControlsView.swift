//
//  ParentControlsView.swift
//  KidsGamesApp
//
//  Feature 5 panel (behind the PIN gate): today's usage per game with
//  limits, per-game daily-limit editing, 7-day history, language selection,
//  sensory channels, the companion memory reset and log export (KG-081), and the feedback form.
//  The first visit shows the sensory setup step instead (KG-025). Status is shown with icon +
//  text, never color alone.
//

import SwiftUI

struct ParentControlsView: View {
    // Internal, not private: the subscription section lives in ParentControlsView+Subscription.swift.
    @Environment(AppServices.self) var services
    @Environment(\.dismiss) private var dismiss
    @State private var companionLog: CompanionLogFile?
    @State private var confirmingCompanionReset = false
    @State private var companionResetFailed = false
    /// The parent's yard choice once touched, stored when the parent area closes so the home screen
    /// never changes under this sheet (KG-095). Nil: untouched, nothing to store.
    @State private var pendingYardHome: Bool?
    var onOpenPaywall: () -> Void = {}
    @State var managingSubscription = false
    @State var subscriptionRestoreFailed = false

    /// Selectable daily limits in minutes; nil = unlimited.
    private static let limitChoices: [Int?] = [nil, 10, 15, 20, 30, 45, 60, 90]

    var body: some View {
        if services.sensoryFeedback.setupCompleted {
            settings
        } else {
            SensorySetupView()
        }
    }

    private var settings: some View {
        NavigationStack {
            List {
                if services.remoteConfig.snapshot.needsUpdateNotice {
                    updateNoticeSection
                }

                Section("parent.todaysUsage") {
                    ForEach(GameCatalog.all) { game in
                        usageRow(for: game)
                    }
                }

                Section("parent.editLimits") {
                    ForEach(GameCatalog.all) { game in
                        limitPicker(for: game)
                    }
                }

                Section("parent.usageHistory") {
                    UsageHistoryView()
                }

                Section("parent.language") {
                    languagePicker
                }

                Section("parent.sensory") {
                    channelToggle("parent.voice", channel: .voice)
                    channelToggle("parent.music", channel: .music)
                    channelToggle("parent.soundEffects", channel: .effects)
                    channelToggle("parent.haptics", channel: .haptics)
                    NavigationLink {
                        MicrophoneSettingView(settings: services.microphoneSettings)
                    } label: {
                        Label("parent.microphone", systemImage: "mic.fill")
                    }
                    .accessibilityIdentifier("parent.microphone")
                }

                companionSection

                contentPacksSection

                parentInsightsSection

                subscriptionSection

                Section {
                    NavigationLink {
                        FeedbackFormView()
                    } label: {
                        Label {
                            Text("parent.feedback")
                        } icon: {
                            Image(systemName: "envelope.fill")
                                .foregroundStyle(Color.kgPrimary)
                        }
                    }
                }

                #if DEBUG
                paymentSimulationSection
                #endif
            }
            .navigationTitle(Text("parent.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("common.done") { dismiss() }
                }
            }
        }
        // Only now the home screen may change: the sheet is closing, so nothing is torn down under it.
        .onDisappear {
            if let pendingYardHome, pendingYardHome != services.homeSettings.yardEnabled {
                services.homeSettings.setYardEnabled(pendingYardHome)
            }
        }
    }

    #if DEBUG
    /// DEBUG only (KG-096): simulate the subscription on this device. Verbatim texts, so release builds
    /// carry no debug strings in the catalog.
    private var paymentSimulationSection: some View {
        @Bindable var subscription = services.subscription
        return Section {
            Picker(selection: $subscription.simulation) {
                Text(verbatim: "Как в магазине").tag(PaymentSimulation.real)
                Text(verbatim: "Подписка активна").tag(PaymentSimulation.subscribed)
                Text(verbatim: "Без подписки").tag(PaymentSimulation.free)
            } label: {
                Text(verbatim: "Оплата")
            }
            .accessibilityIdentifier("debug.paymentSimulation")
        } header: {
            Text(verbatim: "Отладка: оплата (только DEBUG)")
        } footer: {
            Text(verbatim: "Только в отладочной сборке. В App Store-версии этого нет.")
        }
    }
    #endif

    private var companionSection: some View {
        Section("parent.companion") {
            NavigationLink {
                CompanionNameEditView(currentName: services.companionName.name)
            } label: {
                HStack {
                    Label("parent.companion.name", systemImage: "pawprint.fill")
                    Spacer()
                    Text(verbatim: services.companionName.name)
                        .foregroundStyle(Color.kgText.opacity(0.7))
                }
            }

            Button(role: .destructive) {
                confirmingCompanionReset = true
            } label: {
                Label("parent.companion.reset", systemImage: "arrow.counterclockwise")
            }
            .confirmationDialog(Text("parent.companion.reset"), isPresented: $confirmingCompanionReset,
                                titleVisibility: .visible) {
                Button("parent.companion.reset.confirm", role: .destructive) {
                    if services.companionMemory.reset() {
                        CompanionLogFile.removeExported()
                        companionLog = nil
                    } else {
                        companionResetFailed = true
                    }
                }
                Button("parent.companion.cancel", role: .cancel) {}
            } message: {
                Text("parent.companion.reset.message")
            }

            companionLogRow

            Toggle(isOn: Binding(
                get: { pendingYardHome ?? services.homeSettings.yardEnabled },
                set: { pendingYardHome = $0 })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("parent.companion.yardHome")
                    Text("parent.companion.yardHome.footer")
                        .font(.footnote)
                        .foregroundStyle(Color.kgText.opacity(0.7))
                }
            }
            .accessibilityIdentifier("parent.yardHome")
        }
        .alert(Text("parent.companion.reset.failed"), isPresented: $companionResetFailed) {
            Button("common.done", role: .cancel) {}
        }
        .onAppear { companionLog = services.companionMemory.exportedLog().map { CompanionLogFile(data: $0) } }
    }

    /// Icon + text in both states, never colour alone.
    @ViewBuilder private var companionLogRow: some View {
        if let companionLog {
            ShareLink(item: companionLog, preview: SharePreview(CompanionLogFile.fileName)) {
                Label("parent.companion.log", systemImage: "square.and.arrow.up")
            }
        } else {
            Button {} label: {
                HStack {
                    Label("parent.companion.log", systemImage: "square.and.arrow.up")
                    Spacer()
                    Text("parent.companion.empty")
                }
            }
            .disabled(true)
        }
    }

    private func channelToggle(_ titleKey: LocalizedStringKey, channel: SensoryChannel) -> some View {
        Toggle(titleKey, isOn: Binding(
            get: { services.sensoryFeedback.isEnabled(channel) },
            set: { services.sensoryFeedback.setEnabled($0, for: channel) }
        ))
    }

    private func usageRow(for game: GameInfo) -> some View {
        let used = services.timeLimits.minutesUsedToday(for: game.id)
        let limit = services.timeLimits.settings(for: game.id)?.dailyLimitMinutes
        let isFull = limit.map { used >= $0 } ?? false

        return HStack {
            GameIconView(icon: game.icon, tint: game.tint, size: 22)
                .frame(width: 32)
            Text(game.nameKey)
                .foregroundStyle(Color.kgText)
            Spacer()
            if let limit {
                Text("\(used) / \(limit) min")
                    .foregroundStyle(isFull ? Color.kgError : Color.kgText.opacity(0.7))
                // Icon + text, not color alone (WCAG 1.4.1).
                Image(systemName: isFull ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(isFull ? Color.kgError : Color.kgSecondary)
                    .accessibilityLabel(isFull ? Text("timeup.title") : Text(""))
            } else {
                Text("\(used) min")
                    .foregroundStyle(Color.kgText.opacity(0.7))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func limitPicker(for game: GameInfo) -> some View {
        let current = services.timeLimits.settings(for: game.id)?.dailyLimitMinutes
        return Picker(selection: Binding(
            get: { current },
            set: { services.timeLimits.setDailyLimit(game.id, minutes: $0) }
        )) {
            ForEach(Self.limitChoices, id: \.self) { choice in
                if let choice {
                    Text("limit.minutes \(choice)").tag(choice as Int?)
                } else {
                    Text("parent.limit.unlimited").tag(nil as Int?)
                }
            }
        } label: {
            Label {
                Text(game.nameKey)
            } icon: {
                GameIconView(icon: game.icon, tint: game.tint, size: 20)
            }
        }
    }

    private var languagePicker: some View {
        Picker(selection: Binding(
            get: { services.localization.currentLanguage },
            set: { services.localization.setLanguage($0) }
        )) {
            ForEach(AppLanguage.allCases) { language in
                Text(language.displayName).tag(language)
            }
        } label: {
            Label {
                Text("parent.language")
            } icon: {
                Image(systemName: "globe")
                    .foregroundStyle(Color.kgPrimary)
            }
        }
    }
}

private extension ParentControlsView {
    var updateNoticeSection: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("parent.updateNotice.title")
                        .font(.headline)
                    Text("parent.updateNotice.message")
                        .font(.footnote)
                        .foregroundStyle(Color.kgText.opacity(0.75))
                }
            } icon: {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Color.kgAccent)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("parent.updateNotice")
        }
    }
}

#Preview {
    ParentControlsView()
        .environment(PreviewSupport.services())
}
