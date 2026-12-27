//
//  ParentInsightsService.swift
//  KidsGamesApp
//
//  Manages opt-in anonymous weekly binned parent insights (KG-122):
//  - Default OFF: zero network calls while disabled.
//  - Computes previous ISO week's bins from local DailyUsage & GameProgress.
//  - Stores a 2-week SwiftData retry queue with one UUID nonce per week.
//  - Clears the queue and cached band result immediately on opt-out.
//  - Stores no band history beyond the current in-memory result.
//

import Foundation
import KidsGamesAPIClient
import Observation
import SwiftData

nonisolated struct InsightQueueEntry: Sendable, Equatable {
    let week: String
    let activeDaysBin: ActiveDaysBin
    let findAPairLevelsBin: FindAPairLevelsBin
    let nonce: UUID
    let queuedAt: Date
    let sentAt: Date?

    var apiItems: [Components.Schemas.InsightItem] {
        [
            .activeDays(.init(metric: .activeDays, bin: activeDaysBin.apiItemBin)),
            .findAPairLevels(.init(metric: .findAPairLevels, bin: findAPairLevelsBin.apiItemBin))
        ]
    }
}

/// Persists `InsightQueueItem` in its own `ModelContext` so a failed save never
/// interferes with other services' pending writes (mirrors `InstalledContentPackCache`).
struct InsightQueueStore {
    static let maxQueueAgeSeconds: TimeInterval = 14 * 24 * 60 * 60

    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
    }

    func allEntries() -> [InsightQueueEntry] {
        let descriptor = FetchDescriptor<InsightQueueItem>(
            sortBy: [SortDescriptor(\.week, order: .forward)]
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        return rows.compactMap { row in
            guard let activeDays = ActiveDaysBin(rawValue: row.activeDaysBin),
                  let findAPairLevels = FindAPairLevelsBin(rawValue: row.findAPairLevelsBin) else {
                return nil
            }
            return InsightQueueEntry(
                week: row.week,
                activeDaysBin: activeDays,
                findAPairLevelsBin: findAPairLevels,
                nonce: row.nonce,
                queuedAt: row.queuedAt,
                sentAt: row.sentAt
            )
        }
    }

    func entry(for week: String) -> InsightQueueEntry? {
        guard let row = row(for: week),
              let activeDays = ActiveDaysBin(rawValue: row.activeDaysBin),
              let findAPairLevels = FindAPairLevelsBin(rawValue: row.findAPairLevelsBin) else {
            return nil
        }
        return InsightQueueEntry(
            week: row.week,
            activeDaysBin: activeDays,
            findAPairLevelsBin: findAPairLevels,
            nonce: row.nonce,
            queuedAt: row.queuedAt,
            sentAt: row.sentAt
        )
    }

    func enqueueIfMissing(_ bins: InsightBins, now: Date, nonce: UUID = UUID()) {
        if row(for: bins.week) != nil { return }
        let record = InsightQueueItem(
            week: bins.week,
            activeDaysBin: bins.activeDays.rawValue,
            findAPairLevelsBin: bins.findAPairLevels.rawValue,
            nonce: nonce,
            queuedAt: now,
            sentAt: nil
        )
        context.insert(record)
        save()
    }

    func markSent(week: String, at date: Date) {
        guard let existing = row(for: week) else { return }
        existing.sentAt = date
        save()
    }

    func prune(allowedWeeks: Set<String>, now: Date) {
        let descriptor = FetchDescriptor<InsightQueueItem>()
        let rows = (try? context.fetch(descriptor)) ?? []
        var changed = false
        for item in rows {
            let age = now.timeIntervalSince(item.queuedAt)
            let expired = age > Self.maxQueueAgeSeconds || age < 0
            if expired || !allowedWeeks.contains(item.week) {
                context.delete(item)
                changed = true
            }
        }
        if changed {
            save()
        }
    }

    func clearAll() {
        let descriptor = FetchDescriptor<InsightQueueItem>()
        let rows = (try? context.fetch(descriptor)) ?? []
        guard !rows.isEmpty else { return }
        for item in rows {
            context.delete(item)
        }
        save()
    }

    private func row(for week: String) -> InsightQueueItem? {
        let descriptor = FetchDescriptor<InsightQueueItem>(
            predicate: #Predicate { $0.week == week }
        )
        return try? context.fetch(descriptor).first
    }

    private func save() {
        do {
            try context.save()
        } catch {
            context.rollback()
        }
    }
}

@Observable
final class ParentInsightsService {
    private(set) var state: ParentInsightsState

    @ObservationIgnored private let userService: DefaultUserService
    @ObservationIgnored private let queue: InsightQueueStore
    @ObservationIgnored private let usageProvider: () -> [UsageDayRecord]
    @ObservationIgnored private let completedFindAPairLevelsProvider: () -> Int
    @ObservationIgnored private let isRemoteEnabledProvider: () -> Bool
    @ObservationIgnored private let submitter: @Sendable (String, [Components.Schemas.InsightItem], UUID) async -> APIOutcome<Components.Schemas.InsightsAcceptedResponse>
    @ObservationIgnored private let bandFetcher: @Sendable (Components.Schemas.InsightMetric, String, Operations.getInsightBand.Input.Query.binPayload) async -> APIOutcome<Components.Schemas.InsightBand>
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeNonce: () -> UUID
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    init(
        container: ModelContainer,
        userService: DefaultUserService,
        timeLimits: DefaultTimeLimitService,
        progress: DefaultGameProgressService,
        remoteConfig: RemoteConfigService,
        api: APIService,
        now: @escaping () -> Date = { Date() },
        makeNonce: @escaping () -> UUID = { UUID() }
    ) {
        self.userService = userService
        self.queue = InsightQueueStore(container: container)
        self.usageProvider = {
            timeLimits.usageHistory(days: 21).map {
                UsageDayRecord(date: $0.usageDate, secondsPlayed: $0.secondsPlayed)
            }
        }
        self.completedFindAPairLevelsProvider = {
            max(0, progress.progress(for: .findAPair).currentLevel - 1)
        }
        self.isRemoteEnabledProvider = {
            remoteConfig.snapshot.config.features.parentInsights
        }
        self.submitter = { week, items, nonce in
            await api.submitInsights(week: week, items: items, nonce: nonce)
        }
        self.bandFetcher = { metric, week, bin in
            await api.getInsightBand(metric: metric, week: week, bin: bin)
        }
        self.now = now
        self.makeNonce = makeNonce
        self.state = (userService.currentUser?.parentInsightsEnabled ?? false) ? .idle : .disabled
    }

    init(
        container: ModelContainer,
        userService: DefaultUserService,
        usageProvider: @escaping () -> [UsageDayRecord],
        completedFindAPairLevelsProvider: @escaping () -> Int,
        isRemoteEnabledProvider: @escaping () -> Bool = { true },
        submitter: @escaping @Sendable (String, [Components.Schemas.InsightItem], UUID) async -> APIOutcome<Components.Schemas.InsightsAcceptedResponse>,
        bandFetcher: @escaping @Sendable (Components.Schemas.InsightMetric, String, Operations.getInsightBand.Input.Query.binPayload) async -> APIOutcome<Components.Schemas.InsightBand>,
        now: @escaping () -> Date = { Date() },
        makeNonce: @escaping () -> UUID = { UUID() }
    ) {
        self.userService = userService
        self.queue = InsightQueueStore(container: container)
        self.usageProvider = usageProvider
        self.completedFindAPairLevelsProvider = completedFindAPairLevelsProvider
        self.isRemoteEnabledProvider = isRemoteEnabledProvider
        self.submitter = submitter
        self.bandFetcher = bandFetcher
        self.now = now
        self.makeNonce = makeNonce
        self.state = (userService.currentUser?.parentInsightsEnabled ?? false) ? .idle : .disabled
    }

    var isEnabled: Bool {
        userService.currentUser?.parentInsightsEnabled ?? false
    }

    func queuedEntries() -> [InsightQueueEntry] {
        queue.allEntries()
    }

    func setEnabled(_ enabled: Bool) {
        refreshTask?.cancel()
        refreshTask = nil
        if let user = userService.currentUser {
            user.parentInsightsEnabled = enabled
            try? userService.save()
        }
        if enabled {
            state = .idle
        } else {
            queue.clearAll()
            state = .disabled
        }
    }

    /// Re-syncs observable state with the restored user after bootstrap.
    func syncFromUser() {
        state = isEnabled ? (state == .disabled ? .idle : state) : .disabled
    }

    func scheduleRefreshIfEnabled() {
        guard isEnabled else {
            state = .disabled
            return
        }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshIfEnabled()
        }
    }

    func refreshIfEnabled() async {
        guard isEnabled else {
            state = .disabled
            return
        }
        guard isRemoteEnabledProvider() else {
            state = .unavailable
            return
        }

        state = .loading
        let currentDate = now()
        let allowedWeeks = InsightWeek.allowedWeeks(for: currentDate)
        let previousWeek = InsightWeek.previousISOWeek(from: currentDate)

        queue.prune(allowedWeeks: allowedWeeks, now: currentDate)

        let bins = InsightBins.compute(
            usageDays: usageProvider(),
            findAPairLevelsCompleted: completedFindAPairLevelsProvider(),
            forWeek: previousWeek
        )
        queue.enqueueIfMissing(bins, now: currentDate, nonce: makeNonce())

        let hadSubmitFailure = await submitPending(allowedWeeks: allowedWeeks)
        guard isEnabled, !Task.isCancelled else { return }

        guard let targetEntry = queue.entry(for: previousWeek),
              !(hadSubmitFailure && targetEntry.sentAt == nil) else {
            state = .unavailable
            return
        }

        state = await fetchBandsState(for: targetEntry)
    }

    private func submitPending(allowedWeeks: Set<String>) async -> Bool {
        var hadFailure = false
        for item in queue.allEntries() where item.sentAt == nil && allowedWeeks.contains(item.week) {
            guard isEnabled, !Task.isCancelled else { return true }
            let outcome = await submitter(item.week, item.apiItems, item.nonce)
            guard isEnabled, !Task.isCancelled else { return true }
            if case let .ok(response) = outcome, response.accepted {
                queue.markSent(week: item.week, at: now())
            } else {
                hadFailure = true
            }
        }
        return hadFailure
    }

    private func fetchBandsState(for entry: InsightQueueEntry) async -> ParentInsightsState {
        let activeOutcome = await bandFetcher(.activeDays, entry.week, entry.activeDaysBin.queryBin)
        guard isEnabled, !Task.isCancelled else { return state }

        let levelsOutcome = await bandFetcher(.findAPairLevels, entry.week, entry.findAPairLevelsBin.queryBin)
        guard isEnabled, !Task.isCancelled else { return state }

        guard case let .ok(activeBand) = activeOutcome,
              case let .ok(levelsBand) = levelsOutcome else {
            return .unavailable
        }

        return .loaded(
            InsightBandsSnapshot(
                week: entry.week,
                activeDays: InsightBandResult(
                    metric: .activeDays,
                    week: activeBand.week,
                    band: activeBand.band,
                    cohortSize: activeBand.cohortSize
                ),
                findAPairLevels: InsightBandResult(
                    metric: .findAPairLevels,
                    week: levelsBand.week,
                    band: levelsBand.band,
                    cohortSize: levelsBand.cohortSize
                )
            )
        )
    }
}
