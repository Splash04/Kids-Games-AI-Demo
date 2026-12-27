//
//  ParentInsightsModels.swift
//  KidsGamesApp
//
//  Pure UTC ISO-week helpers, coarse bin computation, and gentle localized band
//  presentation for opt-in anonymous parent insights (KG-122).
//  Contract: .okf/api/contract.md and .okf/api/ios-integration.md.
//

import Foundation
import KidsGamesAPIClient

nonisolated enum ActiveDaysBin: String, Codable, Sendable, Equatable, CaseIterable {
    case zero = "0"
    case oneToTwo = "1-2"
    case threeToFour = "3-4"
    case fiveToSeven = "5-7"

    static func from(activeDays: Int) -> ActiveDaysBin {
        switch max(0, activeDays) {
        case 0: .zero
        case 1...2: .oneToTwo
        case 3...4: .threeToFour
        default: .fiveToSeven
        }
    }

    var apiItemBin: Components.Schemas.ActiveDaysInsightItem.binPayload {
        switch self {
        case .zero: ._0
        case .oneToTwo: ._1_hyphen_2
        case .threeToFour: ._3_hyphen_4
        case .fiveToSeven: ._5_hyphen_7
        }
    }

    var queryBin: Operations.getInsightBand.Input.Query.binPayload {
        switch self {
        case .zero: ._0
        case .oneToTwo: ._1_hyphen_2
        case .threeToFour: ._3_hyphen_4
        case .fiveToSeven: ._5_hyphen_7
        }
    }
}

nonisolated enum FindAPairLevelsBin: String, Codable, Sendable, Equatable, CaseIterable {
    case zero = "0"
    case oneToTwo = "1-2"
    case threeToFive = "3-5"
    case sixToTen = "6-10"
    case elevenPlus = "11+"

    static func from(completedLevels: Int) -> FindAPairLevelsBin {
        switch max(0, completedLevels) {
        case 0: .zero
        case 1...2: .oneToTwo
        case 3...5: .threeToFive
        case 6...10: .sixToTen
        default: .elevenPlus
        }
    }

    var apiItemBin: Components.Schemas.FindAPairLevelsInsightItem.binPayload {
        switch self {
        case .zero: ._0
        case .oneToTwo: ._1_hyphen_2
        case .threeToFive: ._3_hyphen_5
        case .sixToTen: ._6_hyphen_10
        case .elevenPlus: ._11_plus_
        }
    }

    var queryBin: Operations.getInsightBand.Input.Query.binPayload {
        switch self {
        case .zero: ._0
        case .oneToTwo: ._1_hyphen_2
        case .threeToFive: ._3_hyphen_5
        case .sixToTen: ._6_hyphen_10
        case .elevenPlus: ._11_plus_
        }
    }
}

nonisolated struct UsageDayRecord: Sendable, Equatable {
    let date: Date
    let secondsPlayed: Int
}

nonisolated struct InsightBins: Sendable, Equatable {
    let week: String
    let activeDays: ActiveDaysBin
    let findAPairLevels: FindAPairLevelsBin

    var apiItems: [Components.Schemas.InsightItem] {
        [
            .activeDays(.init(metric: .activeDays, bin: activeDays.apiItemBin)),
            .findAPairLevels(.init(metric: .findAPairLevels, bin: findAPairLevels.apiItemBin))
        ]
    }

    /// Computes coarse weekly bins from local daily usage rows and completed Find a Pair levels.
    static func compute(
        usageDays: [UsageDayRecord],
        findAPairLevelsCompleted: Int,
        forWeek week: String,
        calendar: Calendar = InsightWeek.utcCalendar
    ) -> InsightBins {
        var activeDates = Set<DateComponents>()
        for entry in usageDays where entry.secondsPlayed > 0 {
            let entryWeek = InsightWeek.isoWeek(for: entry.date, calendar: calendar)
            guard entryWeek == week else { continue }
            let day = calendar.dateComponents([.year, .month, .day], from: entry.date)
            activeDates.insert(day)
        }
        return InsightBins(
            week: week,
            activeDays: .from(activeDays: activeDates.count),
            findAPairLevels: .from(completedLevels: findAPairLevelsCompleted)
        )
    }
}

nonisolated enum InsightWeek {
    static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    /// Formats a date as UTC ISO-8601 week (`YYYY-Www`), matching the backend contract.
    static func isoWeek(for date: Date, calendar: Calendar = utcCalendar) -> String {
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        let year = components.yearForWeekOfYear ?? 1970
        let week = components.weekOfYear ?? 1
        return String(format: "%04d-W%02d", year, week)
    }

    static func previousISOWeek(from date: Date, calendar: Calendar = utcCalendar) -> String {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: date) ?? date.addingTimeInterval(-7 * 86_400)
        return isoWeek(for: sevenDaysAgo, calendar: calendar)
    }

    static func allowedWeeks(for date: Date, calendar: Calendar = utcCalendar) -> Set<String> {
        [isoWeek(for: date, calendar: calendar), previousISOWeek(from: date, calendar: calendar)]
    }
}

nonisolated struct InsightBandResult: Sendable, Equatable {
    let metric: Components.Schemas.InsightMetric
    let week: String
    let band: Components.Schemas.InsightBandValue
    let cohortSize: Int

    var localizationKey: String {
        switch (metric, band) {
        case (_, .notEnoughData):
            "parent.insights.band.notEnoughData"
        case (.activeDays, .top1), (.activeDays, .top10), (.activeDays, .top25):
            "parent.insights.band.activeDays.consistent"
        case (.activeDays, .typical):
            "parent.insights.band.activeDays.typical"
        case (.findAPairLevels, .top1), (.findAPairLevels, .top10), (.findAPairLevels, .top25):
            "parent.insights.band.findAPairLevels.steady"
        case (.findAPairLevels, .typical):
            "parent.insights.band.findAPairLevels.typical"
        }
    }

    var systemImage: String {
        switch band {
        case .notEnoughData:
            "hourglass"
        case .top1, .top10, .top25:
            "sparkles"
        case .typical:
            "leaf.fill"
        }
    }
}

nonisolated struct InsightBandsSnapshot: Sendable, Equatable {
    let week: String
    let activeDays: InsightBandResult
    let findAPairLevels: InsightBandResult
}

nonisolated enum ParentInsightsState: Sendable, Equatable {
    case disabled
    case idle
    case loading
    case loaded(InsightBandsSnapshot)
    case unavailable
}
