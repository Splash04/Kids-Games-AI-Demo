//
//  TimeLimitService.swift
//  KidsGamesApp
//
//  Parental time limits — see .okf/architecture/service-contracts.md.
//  Usage is logged per (user, game, day) in DailyUsage; limits live in
//  TimeLimitSettings. Days reset naturally because usage rows are keyed to
//  start-of-day dates.
//

import Foundation
import Observation
import SwiftData

@Observable
final class DefaultTimeLimitService {
    private let modelContext: ModelContext
    private let userService: DefaultUserService

    init(modelContext: ModelContext, userService: DefaultUserService) {
        self.modelContext = modelContext
        self.userService = userService
    }

    // MARK: - Settings

    func settings(for gameID: GameID) -> TimeLimitSettings? {
        guard let userID = userService.currentUser?.userID else { return nil }
        let raw = gameID.rawValue
        let descriptor = FetchDescriptor<TimeLimitSettings>(
            predicate: #Predicate { $0.userID == userID && $0.gameID == raw }
        )
        return try? modelContext.fetch(descriptor).first
    }

    /// Sets (or clears, with `nil`) the daily limit for a game.
    func setDailyLimit(_ gameID: GameID, minutes: Int?) {
        guard let userID = userService.currentUser?.userID else { return }
        let record = settings(for: gameID) ?? {
            let fresh = TimeLimitSettings(userID: userID, gameID: gameID.rawValue)
            modelContext.insert(fresh)
            return fresh
        }()
        record.dailyLimitMinutes = minutes
        record.lastUpdatedDate = .now
        try? modelContext.save()
    }

    // MARK: - Usage

    func secondsUsedToday(for gameID: GameID) -> Int {
        todayUsage(for: gameID)?.secondsPlayed ?? 0
    }

    func minutesUsedToday(for gameID: GameID) -> Int {
        secondsUsedToday(for: gameID) / 60
    }

    /// Remaining play time today. `nil` means unlimited.
    func remainingTime(for gameID: GameID) -> TimeInterval? {
        guard let record = settings(for: gameID),
              record.isEnabled,
              let limit = record.dailyLimitMinutes else { return nil }
        return max(0, TimeInterval(limit * 60 - secondsUsedToday(for: gameID)))
    }

    func shouldCloseGame(_ gameID: GameID) -> Bool {
        guard let remaining = remainingTime(for: gameID) else { return false }
        return remaining <= 0
    }

    func recordGameTime(_ gameID: GameID, duration: TimeInterval) {
        guard let userID = userService.currentUser?.userID else { return }
        let usage = todayUsage(for: gameID) ?? {
            let fresh = DailyUsage(
                userID: userID,
                gameID: gameID.rawValue,
                usageDate: Calendar.current.startOfDay(for: .now)
            )
            modelContext.insert(fresh)
            return fresh
        }()
        usage.secondsPlayed += Int(duration.rounded())
        usage.sessionCount += 1
        try? modelContext.save()
    }

    /// Usage rows for the last `days` days (all games), for the parent report.
    func usageHistory(days: Int) -> [DailyUsage] {
        guard let userID = userService.currentUser?.userID,
              let cutoff = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now))
        else { return [] }
        let descriptor = FetchDescriptor<DailyUsage>(
            predicate: #Predicate { $0.userID == userID && $0.usageDate >= cutoff },
            sortBy: [SortDescriptor(\.usageDate)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    private func todayUsage(for gameID: GameID) -> DailyUsage? {
        guard let userID = userService.currentUser?.userID else { return nil }
        let raw = gameID.rawValue
        let today = Calendar.current.startOfDay(for: .now)
        let descriptor = FetchDescriptor<DailyUsage>(
            predicate: #Predicate { $0.userID == userID && $0.gameID == raw && $0.usageDate == today }
        )
        return try? modelContext.fetch(descriptor).first
    }
}
