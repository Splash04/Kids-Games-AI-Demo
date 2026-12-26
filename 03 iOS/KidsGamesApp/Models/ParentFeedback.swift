//
//  ParentFeedback.swift
//  KidsGamesApp
//
//  Parent bug reports / feature requests — see .okf/architecture/data-schema.md.
//  Stored locally and queued (`sentToServer == false`) until a delivery
//  channel exists.
//

import Foundation
import SwiftData

extension SchemaV10 {
    @Model
    final class ParentFeedback {
        @Attribute(.unique) var feedbackID: UUID
        var userID: UUID
        /// "bug_report", "feature_request", "general"
        var feedbackType: String
        var title: String
        var message: String
        var attachmentData: Data?
        var timestamp: Date
        var deviceInfo: String?
        /// Explicit parent consent required before uploading (SchemaV10, KG-134).
        var consentGranted: Bool = false
        var sentToServer: Bool

        init(
            userID: UUID,
            feedbackType: String,
            title: String,
            message: String,
            deviceInfo: String? = nil,
            consentGranted: Bool = false
        ) {
            self.feedbackID = UUID()
            self.userID = userID
            self.feedbackType = feedbackType
            self.title = title
            self.message = message
            self.timestamp = .now
            self.deviceInfo = deviceInfo
            self.consentGranted = consentGranted
            self.sentToServer = false
        }
    }
}

typealias ParentFeedback = SchemaV10.ParentFeedback
