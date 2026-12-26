//
//  AnalyticsEvent.swift
//  KidsGamesApp
//
//  Granular event log — see .okf/architecture/data-schema.md. Cached locally; a future
//  batch uploader drains rows where `sentToAnalytics == false`.
//

import Foundation
import SwiftData

extension SchemaV10 {
    @Model
    final class AnalyticsEvent {
        #Index<AnalyticsEvent>([\.sentToAnalytics, \.timestamp])

        @Attribute(.unique) var eventID: UUID
        var userID: UUID
        var gameID: String
        var eventType: String
        var timestamp: Date
        /// Event-specific data, serialized JSON dictionary [String: String].
        var metadata: Data?
        var sentToAnalytics: Bool

        init(userID: UUID, gameID: String, eventType: String, metadata: Data? = nil) {
            self.eventID = UUID()
            self.userID = userID
            self.gameID = gameID
            self.eventType = eventType
            self.timestamp = .now
            self.metadata = metadata
            self.sentToAnalytics = false
        }
    }
}

typealias AnalyticsEvent = SchemaV10.AnalyticsEvent
