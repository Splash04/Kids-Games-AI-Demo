//
//  InsightQueueItem.swift
//  KidsGamesApp
//
//  Local 2-week retry queue for opt-in anonymous weekly binned parent insights
//  (KG-122). Each ISO week carries one random UUID nonce for idempotent retries.
//  Turning opt-in off deletes every queued row.
//

import Foundation
import SwiftData

extension SchemaV10 {
    @Model
    final class InsightQueueItem {
        #Unique<InsightQueueItem>([\.week])

        /// UTC ISO 8601 week identifier (`YYYY-Www`).
        var week: String = ""
        /// Coarse active-days bin (`"0"`, `"1-2"`, `"3-4"`, `"5-7"`).
        var activeDaysBin: String = "0"
        /// Coarse completed Find a Pair levels bin (`"0"`, `"1-2"`, `"3-5"`, `"6-10"`, `"11+"`).
        var findAPairLevelsBin: String = "0"
        /// Idempotency nonce reused across retries for this week.
        var nonce: UUID = UUID()
        var queuedAt: Date = Date.now
        /// Set only after the API returns HTTP 202 `{ accepted: true }`.
        var sentAt: Date?

        init(
            week: String,
            activeDaysBin: String,
            findAPairLevelsBin: String,
            nonce: UUID = UUID(),
            queuedAt: Date = .now,
            sentAt: Date? = nil
        ) {
            self.week = week
            self.activeDaysBin = activeDaysBin
            self.findAPairLevelsBin = findAPairLevelsBin
            self.nonce = nonce
            self.queuedAt = queuedAt
            self.sentAt = sentAt
        }
    }
}

typealias InsightQueueItem = SchemaV10.InsightQueueItem
