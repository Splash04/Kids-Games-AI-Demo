//
//  FeedbackService.swift
//  KidsGamesApp
//
//  Manages local parent feedback queue, consent-gated idempotent delivery,
//  and local + remote deletion (KG-134).
//  - Device info is strictly limited to app version and OS version (no model/ID).
//  - Rows without `consentGranted == true` are never sent.
//  - `sentToServer` becomes `true` only after HTTP 202 `{ accepted: true }`.
//

import Foundation
import KidsGamesAPIClient
import Observation
import SwiftData

nonisolated struct MinimalDeviceInfo: Sendable, Equatable {
    let appVersion: String
    let osVersion: String

    /// Extracts only app version and OS version — never device model or identifiers.
    static func current(
        bundle: Bundle = .main,
        processInfo: ProcessInfo = .processInfo
    ) -> MinimalDeviceInfo {
        let rawVersion = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.0.0"
        let appVersion = String(rawVersion.prefix(32))
        let os = processInfo.operatingSystemVersion
        let osVersion = String("iOS \(os.majorVersion).\(os.minorVersion)".prefix(32))
        return MinimalDeviceInfo(appVersion: appVersion.isEmpty ? "1.0.0" : appVersion, osVersion: osVersion)
    }

    static func parse(from stored: String?) -> MinimalDeviceInfo? {
        guard let stored, !stored.isEmpty else { return nil }
        let parts = stored.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            return nil
        }
        return MinimalDeviceInfo(appVersion: String(parts[0].prefix(32)), osVersion: String(parts[1].prefix(32)))
    }

    var encoded: String {
        "\(appVersion)|\(osVersion)"
    }
}

nonisolated struct FeedbackSubmissionPayload: Sendable, Equatable {
    let feedbackID: UUID
    let feedbackType: Components.Schemas.FeedbackType
    let title: String
    let message: String
    let appVersion: String?
    let osVersion: String?
}

nonisolated struct FeedbackItemSnapshot: Sendable, Equatable, Identifiable {
    let feedbackID: UUID
    let feedbackType: String
    let title: String
    let message: String
    let timestamp: Date
    let consentGranted: Bool
    let sentToServer: Bool

    var id: UUID { feedbackID }
}

@Observable
final class FeedbackService {
    private(set) var items: [FeedbackItemSnapshot] = []

    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let userService: DefaultUserService
    @ObservationIgnored private let submitter: @Sendable (FeedbackSubmissionPayload) async -> APIOutcome<Components.Schemas.FeedbackAcceptedResponse>
    @ObservationIgnored private let deleter: @Sendable (UUID) async -> APIOutcome<Components.Schemas.FeedbackDeletedResponse>
    @ObservationIgnored private let deviceInfoProvider: () -> MinimalDeviceInfo
    @ObservationIgnored private var flushTask: Task<Void, Never>?

    init(
        modelContext: ModelContext,
        userService: DefaultUserService,
        api: APIService,
        deviceInfoProvider: @escaping () -> MinimalDeviceInfo = { .current() }
    ) {
        self.modelContext = modelContext
        self.userService = userService
        self.submitter = { payload in
            await api.submitFeedback(
                Components.Schemas.FeedbackSubmission(
                    feedbackId: payload.feedbackID.uuidString.lowercased(),
                    feedbackType: payload.feedbackType,
                    title: payload.title,
                    message: payload.message,
                    consent: true,
                    appVersion: payload.appVersion,
                    osVersion: payload.osVersion
                )
            )
        }
        self.deleter = { feedbackID in
            await api.deleteFeedback(feedbackId: feedbackID)
        }
        self.deviceInfoProvider = deviceInfoProvider
        reloadItems()
    }

    init(
        modelContext: ModelContext,
        userService: DefaultUserService,
        submitter: @escaping @Sendable (FeedbackSubmissionPayload) async -> APIOutcome<Components.Schemas.FeedbackAcceptedResponse>,
        deleter: @escaping @Sendable (UUID) async -> APIOutcome<Components.Schemas.FeedbackDeletedResponse>,
        deviceInfoProvider: @escaping () -> MinimalDeviceInfo = { .current() }
    ) {
        self.modelContext = modelContext
        self.userService = userService
        self.submitter = submitter
        self.deleter = deleter
        self.deviceInfoProvider = deviceInfoProvider
        reloadItems()
    }

    func reloadItems() {
        let descriptor = FetchDescriptor<ParentFeedback>(
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        let rows = (try? modelContext.fetch(descriptor)) ?? []
        items = rows.map { row in
            FeedbackItemSnapshot(
                feedbackID: row.feedbackID,
                feedbackType: row.feedbackType,
                title: row.title,
                message: row.message,
                timestamp: row.timestamp,
                consentGranted: row.consentGranted,
                sentToServer: row.sentToServer
            )
        }
    }

    /// Saves feedback locally and attempts delivery only when `consent == true`.
    /// Returns `true` only when the server accepted the item with HTTP 202.
    @discardableResult
    func saveAndAttemptDelivery(
        feedbackType: String,
        title: String,
        message: String,
        consent: Bool
    ) async -> Bool {
        guard let userID = userService.currentUser?.userID else { return false }
        let trimmedTitle = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        let trimmedMessage = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000))
        guard !trimmedTitle.isEmpty, !trimmedMessage.isEmpty else { return false }

        let info = deviceInfoProvider()
        let record = ParentFeedback(
            userID: userID,
            feedbackType: feedbackType,
            title: trimmedTitle,
            message: trimmedMessage,
            deviceInfo: info.encoded,
            consentGranted: consent
        )
        modelContext.insert(record)
        try? modelContext.save()
        reloadItems()

        guard consent else { return false }
        await flushPending()
        return items.first(where: { $0.feedbackID == record.feedbackID })?.sentToServer ?? false
    }

    func scheduleFlush() {
        flushTask?.cancel()
        flushTask = Task { [weak self] in
            guard let self else { return }
            await self.flushPending()
        }
    }

    /// Sends only consented, unsent rows. Uses `feedbackID` as idempotency key and marks
    /// `sentToServer = true` strictly after HTTP 202 `{ accepted: true }`.
    func flushPending() async {
        let descriptor = FetchDescriptor<ParentFeedback>(
            predicate: #Predicate { $0.consentGranted == true && $0.sentToServer == false },
            sortBy: [SortDescriptor(\.timestamp, order: .forward)]
        )
        let pending = (try? modelContext.fetch(descriptor)) ?? []
        for row in pending {
            guard !Task.isCancelled else { return }
            let type = Components.Schemas.FeedbackType(rawValue: row.feedbackType) ?? .general
            let info = MinimalDeviceInfo.parse(from: row.deviceInfo)
            let payload = FeedbackSubmissionPayload(
                feedbackID: row.feedbackID,
                feedbackType: type,
                title: row.title,
                message: row.message,
                appVersion: info?.appVersion,
                osVersion: info?.osVersion
            )
            let outcome = await submitter(payload)
            guard !Task.isCancelled else { return }
            if case let .ok(response) = outcome, response.accepted {
                row.sentToServer = true
                try? modelContext.save()
            }
        }
        reloadItems()
    }

    /// Deletes locally immediately and requests remote deletion if the item was delivered.
    @discardableResult
    func delete(_ feedbackID: UUID) async -> Bool {
        let descriptor = FetchDescriptor<ParentFeedback>(
            predicate: #Predicate { $0.feedbackID == feedbackID }
        )
        guard let row = try? modelContext.fetch(descriptor).first else {
            return false
        }
        let wasSent = row.sentToServer
        modelContext.delete(row)
        try? modelContext.save()
        reloadItems()

        guard wasSent else { return true }
        let outcome = await deleter(feedbackID)
        if case let .ok(response) = outcome {
            return response.deleted
        }
        return false
    }
}
