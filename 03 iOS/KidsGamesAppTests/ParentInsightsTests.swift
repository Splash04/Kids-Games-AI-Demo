//
//  ParentInsightsTests.swift
//  KidsGamesAppTests
//
//  Covers KG-122:
//  - Opt-out (default) sends zero requests
//  - Pure UTC ISO-week calculation and coarse bin mapping
//  - Idempotent retry preserves the stored nonce across failures
//  - Already-sent weeks are not resent
//  - Turning opt-in off clears the queue and band result
//  - Entries older than 2 weeks are pruned
//  - Gentle localized copy for notEnoughData and unavailable fallback
//

import Foundation
import KidsGamesAPIClient
@testable import KidsGamesApp
import SwiftData
import Testing

private actor InsightsCallRecorder {
    struct Submission: Sendable {
        let week: String
        let items: [Components.Schemas.InsightItem]
        let nonce: UUID
    }

    struct BandQuery: Sendable {
        let metric: Components.Schemas.InsightMetric
        let week: String
        let bin: Operations.getInsightBand.Input.Query.binPayload
    }

    private(set) var submissions: [Submission] = []
    private(set) var bandQueries: [BandQuery] = []
    private var submitResults: [APIOutcome<Components.Schemas.InsightsAcceptedResponse>]
    private var bandResult: APIOutcome<Components.Schemas.InsightBandValue>

    init(
        submitResults: [APIOutcome<Components.Schemas.InsightsAcceptedResponse>] = [.ok(.init(accepted: true))],
        bandResult: APIOutcome<Components.Schemas.InsightBandValue> = .ok(.top25)
    ) {
        self.submitResults = submitResults
        self.bandResult = bandResult
    }

    func submit(
        week: String,
        items: [Components.Schemas.InsightItem],
        nonce: UUID
    ) -> APIOutcome<Components.Schemas.InsightsAcceptedResponse> {
        submissions.append(.init(week: week, items: items, nonce: nonce))
        guard !submitResults.isEmpty else { return .ok(.init(accepted: true)) }
        if submitResults.count == 1 {
            return submitResults[0]
        }
        return submitResults.removeFirst()
    }

    func fetchBand(
        metric: Components.Schemas.InsightMetric,
        week: String,
        bin: Operations.getInsightBand.Input.Query.binPayload
    ) -> APIOutcome<Components.Schemas.InsightBand> {
        bandQueries.append(BandQuery(metric: metric, week: week, bin: bin))
        switch bandResult {
        case let .ok(band):
            return .ok(.init(metric: metric, week: week, band: band, cohortSize: band == .notEnoughData ? 10 : 40))
        case let .unavailable(reason):
            return .unavailable(reason)
        }
    }

    var submitCount: Int { submissions.count }
    var bandCount: Int { bandQueries.count }
}

private nonisolated func utcDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var comps = DateComponents()
    comps.calendar = InsightWeek.utcCalendar
    comps.timeZone = TimeZone(secondsFromGMT: 0)
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = 12
    guard let date = comps.date else {
        fatalError("Invalid test date \(year)-\(month)-\(day)")
    }
    return date
}

struct ParentInsightsBinTests {
    @Test func mapsActiveDaysAndFindAPairLevelsToContractBins() {
        #expect(ActiveDaysBin.from(activeDays: 0) == .zero)
        #expect(ActiveDaysBin.from(activeDays: 1) == .oneToTwo)
        #expect(ActiveDaysBin.from(activeDays: 2) == .oneToTwo)
        #expect(ActiveDaysBin.from(activeDays: 3) == .threeToFour)
        #expect(ActiveDaysBin.from(activeDays: 4) == .threeToFour)
        #expect(ActiveDaysBin.from(activeDays: 5) == .fiveToSeven)
        #expect(ActiveDaysBin.from(activeDays: 7) == .fiveToSeven)

        #expect(FindAPairLevelsBin.from(completedLevels: 0) == .zero)
        #expect(FindAPairLevelsBin.from(completedLevels: 1) == .oneToTwo)
        #expect(FindAPairLevelsBin.from(completedLevels: 2) == .oneToTwo)
        #expect(FindAPairLevelsBin.from(completedLevels: 3) == .threeToFive)
        #expect(FindAPairLevelsBin.from(completedLevels: 5) == .threeToFive)
        #expect(FindAPairLevelsBin.from(completedLevels: 6) == .sixToTen)
        #expect(FindAPairLevelsBin.from(completedLevels: 10) == .sixToTen)
        #expect(FindAPairLevelsBin.from(completedLevels: 11) == .elevenPlus)
        #expect(FindAPairLevelsBin.from(completedLevels: 42) == .elevenPlus)
    }

    @Test func computesPreviousUTCISOWeekAcrossYearBoundary() {
        // 2027-01-01 is Friday of 2026-W53; previous week is 2026-W52.
        let newYearsDay = utcDate(2027, 1, 1)
        #expect(InsightWeek.isoWeek(for: newYearsDay) == "2026-W53")
        #expect(InsightWeek.previousISOWeek(from: newYearsDay) == "2026-W52")

        // 2026-12-23 is Wednesday of 2026-W52; previous week is 2026-W51.
        let wednesday = utcDate(2026, 12, 23)
        #expect(InsightWeek.isoWeek(for: wednesday) == "2026-W52")
        #expect(InsightWeek.previousISOWeek(from: wednesday) == "2026-W51")
    }

    @Test func countsOnlyActiveDaysInTargetWeek() {
        let usage = [
            // 2026-W51 (Mon Dec 14 - Sun Dec 20)
            UsageDayRecord(date: utcDate(2026, 12, 14), secondsPlayed: 300),
            UsageDayRecord(date: utcDate(2026, 12, 14), secondsPlayed: 120), // same day, counted once
            UsageDayRecord(date: utcDate(2026, 12, 15), secondsPlayed: 0),   // zero seconds, ignored
            UsageDayRecord(date: utcDate(2026, 12, 16), secondsPlayed: 60),
            UsageDayRecord(date: utcDate(2026, 12, 19), secondsPlayed: 180),
            // 2026-W52 (different week, ignored)
            UsageDayRecord(date: utcDate(2026, 12, 21), secondsPlayed: 900)
        ]

        let bins = InsightBins.compute(
            usageDays: usage,
            findAPairLevelsCompleted: 7,
            forWeek: "2026-W51"
        )
        #expect(bins.week == "2026-W51")
        #expect(bins.activeDays == .threeToFour)
        #expect(bins.findAPairLevels == .sixToTen)
        #expect(bins.apiItems.count == 2)
    }

    @Test func bandCopyUsesGentleLocalizationKeysAndIcons() {
        let notEnough = InsightBandResult(metric: .activeDays, week: "2026-W51", band: .notEnoughData, cohortSize: 10)
        #expect(notEnough.localizationKey == "parent.insights.band.notEnoughData")
        #expect(notEnough.systemImage == "hourglass")

        let consistent = InsightBandResult(metric: .activeDays, week: "2026-W51", band: .top25, cohortSize: 40)
        #expect(consistent.localizationKey == "parent.insights.band.activeDays.consistent")
        #expect(consistent.systemImage == "sparkles")

        let typicalDays = InsightBandResult(metric: .activeDays, week: "2026-W51", band: .typical, cohortSize: 40)
        #expect(typicalDays.localizationKey == "parent.insights.band.activeDays.typical")
        #expect(typicalDays.systemImage == "leaf.fill")

        let steadyLevels = InsightBandResult(metric: .findAPairLevels, week: "2026-W51", band: .top10, cohortSize: 50)
        #expect(steadyLevels.localizationKey == "parent.insights.band.findAPairLevels.steady")
        #expect(steadyLevels.systemImage == "sparkles")

        let typicalLevels = InsightBandResult(metric: .findAPairLevels, week: "2026-W51", band: .typical, cohortSize: 30)
        #expect(typicalLevels.localizationKey == "parent.insights.band.findAPairLevels.typical")
        #expect(typicalLevels.systemImage == "leaf.fill")
    }
}

@MainActor
struct ParentInsightsServiceTests {
    private func makeService(
        inMemoryName: String,
        recorder: InsightsCallRecorder,
        now: Date = utcDate(2026, 12, 23),
        nonce: UUID = UUID(uuid: (1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4)),
        remoteEnabled: Bool = true
    ) async throws -> (ModelContainer, ParentInsightsService) {
        let container = try KidsGamesStore.makeContainer(inMemoryName: inMemoryName)
        let userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()

        let service = ParentInsightsService(
            container: container,
            userService: userService,
            usageProvider: { [UsageDayRecord(date: utcDate(2026, 12, 16), secondsPlayed: 300)] },
            completedFindAPairLevelsProvider: { 4 },
            isRemoteEnabledProvider: { remoteEnabled },
            submitter: { week, items, id in await recorder.submit(week: week, items: items, nonce: id) },
            bandFetcher: { metric, week, bin in await recorder.fetchBand(metric: metric, week: week, bin: bin) },
            now: { now },
            makeNonce: { nonce }
        )
        return (container, service)
    }

    @Test func optOutDefaultSendsZeroRequests() async throws {
        let recorder = InsightsCallRecorder()
        let (container, service) = try await makeService(inMemoryName: "insights-opt-out", recorder: recorder)
        defer { withExtendedLifetime(container) {} }

        #expect(service.isEnabled == false)
        #expect(service.state == .disabled)

        await service.refreshIfEnabled()

        #expect(await recorder.submitCount == 0)
        #expect(await recorder.bandCount == 0)
        #expect(service.queuedEntries().isEmpty)
        #expect(service.state == .disabled)
    }

    @Test func retryReusesSameNonceAndDoesNotResendAfterSuccess() async throws {
        let fixedNonce = UUID(uuid: (0xAA, 0xBB, 0xCC, 0xDD, 0x11, 0x22, 0x33, 0x44,
                                     0x55, 0x66, 0x77, 0x88, 0x99, 0x00, 0xAA, 0xBB))
        let recorder = InsightsCallRecorder(
            submitResults: [.unavailable(.offline), .ok(.init(accepted: true))],
            bandResult: .ok(.top25)
        )
        let (container, service) = try await makeService(
            inMemoryName: "insights-retry",
            recorder: recorder,
            nonce: fixedNonce
        )
        defer { withExtendedLifetime(container) {} }

        service.setEnabled(true)

        // First attempt fails offline — item stays queued with stored nonce.
        await service.refreshIfEnabled()
        #expect(service.state == .unavailable)
        let queuedAfterFail = service.queuedEntries()
        #expect(queuedAfterFail.count == 1)
        #expect(queuedAfterFail[0].sentAt == nil)
        #expect(queuedAfterFail[0].nonce == fixedNonce)

        // Second attempt succeeds with the exact same nonce.
        await service.refreshIfEnabled()
        let submissions = await recorder.submissions
        #expect(submissions.count == 2)
        #expect(submissions[0].nonce == fixedNonce)
        #expect(submissions[1].nonce == fixedNonce)
        #expect(service.queuedEntries().first?.sentAt != nil)
        if case let .loaded(snapshot) = service.state {
            #expect(snapshot.week == "2026-W51")
            #expect(snapshot.activeDays.band == .top25)
        } else {
            Issue.record("Expected loaded insight bands after successful retry")
        }

        // Third attempt does not resend the already-accepted week.
        await service.refreshIfEnabled()
        #expect(await recorder.submitCount == 2)
    }

    @Test func optOutClearsQueueAndCurrentState() async throws {
        let recorder = InsightsCallRecorder(submitResults: [.unavailable(.offline)])
        let (container, service) = try await makeService(inMemoryName: "insights-clear", recorder: recorder)
        defer { withExtendedLifetime(container) {} }

        service.setEnabled(true)
        await service.refreshIfEnabled()
        #expect(service.queuedEntries().count == 1)

        service.setEnabled(false)
        #expect(service.isEnabled == false)
        #expect(service.state == .disabled)
        #expect(service.queuedEntries().isEmpty)
    }

    @Test func prunesQueueEntriesOlderThanTwoWeeks() async throws {
        let recorder = InsightsCallRecorder()
        let now = utcDate(2026, 12, 23)
        let (container, service) = try await makeService(inMemoryName: "insights-prune", recorder: recorder, now: now)
        defer { withExtendedLifetime(container) {} }

        // Seed a stale item from 3 weeks earlier.
        let stale = InsightQueueItem(
            week: "2026-W48",
            activeDaysBin: "1-2",
            findAPairLevelsBin: "0",
            queuedAt: now.addingTimeInterval(-21 * 86_400)
        )
        container.mainContext.insert(stale)
        try container.mainContext.save()

        service.setEnabled(true)
        await service.refreshIfEnabled()

        let entries = service.queuedEntries()
        #expect(entries.contains(where: { $0.week == "2026-W48" }) == false)
        #expect(entries.contains(where: { $0.week == "2026-W51" }))
    }

    @Test func notEnoughDataAndUnavailableProduceExpectedStates() async throws {
        let notEnoughRecorder = InsightsCallRecorder(bandResult: .ok(.notEnoughData))
        let (c1, s1) = try await makeService(inMemoryName: "insights-small-cohort", recorder: notEnoughRecorder)
        defer { withExtendedLifetime(c1) {} }
        s1.setEnabled(true)
        await s1.refreshIfEnabled()

        if case let .loaded(snapshot) = s1.state {
            #expect(snapshot.activeDays.band == .notEnoughData)
            #expect(snapshot.activeDays.localizationKey == "parent.insights.band.notEnoughData")
        } else {
            Issue.record("Expected .loaded(.notEnoughData)")
        }

        let offlineRecorder = InsightsCallRecorder(bandResult: .unavailable(.offline))
        let (c2, s2) = try await makeService(inMemoryName: "insights-band-offline", recorder: offlineRecorder)
        defer { withExtendedLifetime(c2) {} }
        s2.setEnabled(true)
        await s2.refreshIfEnabled()
        #expect(s2.state == .unavailable)

        let remoteOffRecorder = InsightsCallRecorder()
        let (c3, s3) = try await makeService(
            inMemoryName: "insights-remote-off",
            recorder: remoteOffRecorder,
            remoteEnabled: false
        )
        defer { withExtendedLifetime(c3) {} }
        s3.setEnabled(true)
        s3.syncFromUser()
        await s3.refreshIfEnabled()
        #expect(s3.state == .unavailable)
        #expect(await remoteOffRecorder.submitCount == 0)

        let c4 = try KidsGamesStore.makeContainer(inMemoryName: "insights-app-services")
        let services = AppServices(modelContext: c4.mainContext, api: APIService(environment: nil))
        try await services.userService.createOrRestoreUser()
        services.parentInsights.syncFromUser()
        services.parentInsights.scheduleRefreshIfEnabled()
        #expect(services.parentInsights.isEnabled == false)
        #expect(services.parentInsights.state == .disabled)
        services.parentInsights.setEnabled(true)
        await services.parentInsights.refreshIfEnabled()
        #expect(services.parentInsights.state == .unavailable)
        withExtendedLifetime(c4) {}
    }
}
