//
//  UsageHistoryView.swift
//  KidsGamesApp
//
//  7-day usage summary (Feature 5): simple accessible bar row per day,
//  total minutes across all games. Custom capsules keep it dependency-free.
//

import SwiftUI

struct UsageHistoryView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let days = lastSevenDays()
        let maxMinutes = max(days.map(\.minutes).max() ?? 0, 1)

        HStack(alignment: .bottom, spacing: 10) {
            ForEach(days, id: \.date) { day in
                VStack(spacing: 6) {
                    Text("\(day.minutes)")
                        .font(.caption2)
                        .foregroundStyle(Color.kgText.opacity(0.7))
                    Capsule()
                        .fill(Color.kgPrimary.opacity(day.minutes == 0 ? 0.15 : 0.8))
                        .frame(height: max(6, CGFloat(day.minutes) / CGFloat(maxMinutes) * 80))
                    Text(day.label)
                        .font(.caption2)
                        .foregroundStyle(Color.kgText)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.label): \(day.minutes) min")
            }
        }
        .padding(.vertical, 8)
    }

    private struct DayUsage {
        let date: Date
        let label: String
        let minutes: Int
    }

    private func lastSevenDays() -> [DayUsage] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let history = services.timeLimits.usageHistory(days: 7)
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE" // single-letter weekday

        return (0..<7).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let minutes = history
                .filter { calendar.isDate($0.usageDate, inSameDayAs: date) }
                .reduce(0) { $0 + $1.minutesPlayed }
            return DayUsage(date: date, label: formatter.string(from: date), minutes: minutes)
        }
    }
}
