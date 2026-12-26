//
//  FeedbackFormView.swift
//  KidsGamesApp
//
//  Parent feedback form (KG-134). Requires explicit opt-in consent before any
//  item is uploaded; device info is strictly app version + OS version.
//  Distinguishes "saved on device" from "delivered" (HTTP 202 only) and allows
//  deleting saved or delivered items.
//

import SwiftUI

struct FeedbackFormView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss

    @State private var feedbackType = "general"
    @State private var title = ""
    @State private var message = ""
    @State private var consentGranted = false
    @State private var isSubmitting = false
    @State private var resultAlert: FeedbackSubmitOutcome?

    private enum FeedbackSubmitOutcome: Identifiable {
        case delivered
        case savedLocally

        var id: String {
            switch self {
            case .delivered: "delivered"
            case .savedLocally: "savedLocally"
            }
        }
    }

    var body: some View {
        Form {
            Picker("feedback.type", selection: $feedbackType) {
                Text("feedback.type.bug").tag("bug_report")
                Text("feedback.type.feature").tag("feature_request")
                Text("feedback.type.general").tag("general")
            }
            TextField("feedback.subject", text: $title)
            Section("feedback.message") {
                TextEditor(text: $message)
                    .frame(minHeight: 120)
            }
            Section {
                Toggle("feedback.consent.toggle", isOn: $consentGranted)
                    .accessibilityIdentifier("feedback.consent.toggle")
            } footer: {
                Text("feedback.consent.footer")
            }
            Button {
                Task { await submit() }
            } label: {
                Text(consentGranted ? "feedback.send" : "feedback.saveLocally")
                    .frame(maxWidth: .infinity, minHeight: DesignMetrics.minTouchTarget)
            }
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || isSubmitting)

            if !services.feedback.items.isEmpty {
                Section("feedback.history.title") {
                    ForEach(services.feedback.items) { item in
                        historyRow(for: item)
                    }
                }
            }
        }
        .navigationTitle(Text("parent.feedback"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            services.feedback.reloadItems()
        }
        .alert(item: $resultAlert) { outcome in
            Alert(
                title: Text(outcome == .delivered ? "feedback.delivered" : "feedback.savedOnDevice"),
                dismissButton: .default(Text("common.ok")) { dismiss() }
            )
        }
    }

    private func historyRow(for item: FeedbackItemSnapshot) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title)
                    .font(.headline)
                Label(
                    item.sentToServer ? "feedback.status.delivered" : "feedback.status.local",
                    systemImage: item.sentToServer ? "checkmark.circle.fill" : "internaldrive"
                )
                .font(.footnote)
                .foregroundStyle(Color.kgText.opacity(0.75))
            }
            Spacer()
            Button(role: .destructive) {
                Task { await services.feedback.delete(item.feedbackID) }
            } label: {
                Image(systemName: "trash")
                    .frame(minWidth: DesignMetrics.minTouchTarget, minHeight: DesignMetrics.minTouchTarget)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("feedback.delete"))
        }
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        let delivered = await services.feedback.saveAndAttemptDelivery(
            feedbackType: feedbackType,
            title: title,
            message: message,
            consent: consentGranted
        )
        resultAlert = delivered ? .delivered : .savedLocally
    }
}
