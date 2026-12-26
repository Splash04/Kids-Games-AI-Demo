//
//  FeedbackServiceTests.swift
//  KidsGamesAppTests
//
//  Covers KG-134:
//  - Consent required: rows with consentGranted == false are never sent
//  - Minimal device info contains app version + OS version only (no model/ID)
//  - Never claims delivered before HTTP 202; retry reuses the same feedbackID
//  - Deleting local-only or delivered items cleans local store and calls remote DELETE
//

import Foundation
import KidsGamesAPIClient
@testable import KidsGamesApp
import SwiftData
import Testing

private actor FeedbackRecorder {
    private(set) var submissions: [FeedbackSubmissionPayload] = []
    private(set) var deletedIDs: [UUID] = []
    private var submitResults: [APIOutcome<Components.Schemas.FeedbackAcceptedResponse>]
    private var deleteResult: APIOutcome<Components.Schemas.FeedbackDeletedResponse>

    init(
        submitResults: [APIOutcome<Components.Schemas.FeedbackAcceptedResponse>] = [.ok(.init(accepted: true))],
        deleteResult: APIOutcome<Components.Schemas.FeedbackDeletedResponse> = .ok(.init(deleted: true))
    ) {
        self.submitResults = submitResults
        self.deleteResult = deleteResult
    }

    func submit(_ payload: FeedbackSubmissionPayload) -> APIOutcome<Components.Schemas.FeedbackAcceptedResponse> {
        submissions.append(payload)
        guard !submitResults.isEmpty else { return .ok(.init(accepted: true)) }
        if submitResults.count == 1 { return submitResults[0] }
        return submitResults.removeFirst()
    }

    func delete(_ id: UUID) -> APIOutcome<Components.Schemas.FeedbackDeletedResponse> {
        deletedIDs.append(id)
        return deleteResult
    }

    var submitCount: Int { submissions.count }
}

@MainActor
struct FeedbackServiceTests {
    private func makeService(
        inMemoryName: String,
        recorder: FeedbackRecorder
    ) async throws -> (ModelContainer, FeedbackService) {
        let container = try KidsGamesStore.makeContainer(inMemoryName: inMemoryName)
        let userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
        let service = FeedbackService(
            modelContext: container.mainContext,
            userService: userService,
            submitter: { payload in await recorder.submit(payload) },
            deleter: { id in await recorder.delete(id) },
            deviceInfoProvider: { MinimalDeviceInfo(appVersion: "1.2.3", osVersion: "iOS 18.2") }
        )
        return (container, service)
    }

    @Test func minimalDeviceInfoRoundTripsWithoutDeviceModel() {
        let info = MinimalDeviceInfo.current()
        #expect(!info.appVersion.isEmpty)
        #expect(info.osVersion.hasPrefix("iOS "))
        #expect(MinimalDeviceInfo.parse(from: info.encoded) == info)
        #expect(MinimalDeviceInfo.parse(from: "iPhone16,1") == nil)
    }

    @Test func withoutConsentNothingIsSent() async throws {
        let recorder = FeedbackRecorder()
        let (container, service) = try await makeService(inMemoryName: "feedback-no-consent", recorder: recorder)
        defer { withExtendedLifetime(container) {} }

        let delivered = await service.saveAndAttemptDelivery(
            feedbackType: "general",
            title: "Offline note",
            message: "Keep on device only.",
            consent: false
        )
        #expect(delivered == false)
        #expect(service.items.count == 1)
        #expect(service.items[0].consentGranted == false)
        #expect(service.items[0].sentToServer == false)

        await service.flushPending()
        #expect(await recorder.submitCount == 0)
    }

    @Test func retryIsIdempotentAndOnlyMarksDeliveredAfter202() async throws {
        let recorder = FeedbackRecorder(submitResults: [.unavailable(.offline), .ok(.init(accepted: true))])
        let (container, service) = try await makeService(inMemoryName: "feedback-retry", recorder: recorder)
        defer { withExtendedLifetime(container) {} }

        let firstAttempt = await service.saveAndAttemptDelivery(
            feedbackType: "bug_report",
            title: "Sound delay",
            message: "Small pause after tap.",
            consent: true
        )
        #expect(firstAttempt == false)
        #expect(service.items[0].sentToServer == false)
        let id = service.items[0].feedbackID

        await service.flushPending()
        let submissions = await recorder.submissions
        #expect(submissions.count == 2)
        #expect(submissions[0].feedbackID == id)
        #expect(submissions[1].feedbackID == id)
        #expect(submissions[0].appVersion == "1.2.3")
        #expect(submissions[0].osVersion == "iOS 18.2")
        #expect(service.items[0].sentToServer == true)

        // Already delivered item is never resent.
        await service.flushPending()
        #expect(await recorder.submitCount == 2)
    }

    @Test func deleteRemovesLocalAndRemoteWhenDelivered() async throws {
        let recorder = FeedbackRecorder()
        let (container, service) = try await makeService(inMemoryName: "feedback-delete", recorder: recorder)
        defer { withExtendedLifetime(container) {} }

        _ = await service.saveAndAttemptDelivery(
            feedbackType: "general",
            title: "Local note",
            message: "Delete before send.",
            consent: false
        )
        let localID = service.items[0].feedbackID
        #expect(await service.delete(localID) == true)
        #expect(service.items.isEmpty)
        #expect(await recorder.deletedIDs.isEmpty)

        let delivered = await service.saveAndAttemptDelivery(
            feedbackType: "feature_request",
            title: "More animals",
            message: "Please add owls.",
            consent: true
        )
        #expect(delivered == true)
        let remoteID = service.items[0].feedbackID
        #expect(await service.delete(remoteID) == true)
        #expect(service.items.isEmpty)
        #expect(await recorder.deletedIDs == [remoteID])
        #expect(await service.delete(UUID()) == false)
    }

    @Test func appServicesFeedbackInitHandlesUnconfiguredAPI() async throws {
        let container = try KidsGamesStore.makeContainer(inMemoryName: "feedback-app-services")
        let services = AppServices(modelContext: container.mainContext, api: APIService(environment: nil))
        try await services.userService.createOrRestoreUser()

        let delivered = await services.feedback.saveAndAttemptDelivery(
            feedbackType: "general",
            title: "Offline test",
            message: "Unconfigured API.",
            consent: true
        )
        #expect(delivered == false)
        #expect(services.feedback.items.count == 1)
        #expect(services.feedback.items[0].sentToServer == false)
        services.feedback.scheduleFlush()
        withExtendedLifetime(container) {}
    }
}
