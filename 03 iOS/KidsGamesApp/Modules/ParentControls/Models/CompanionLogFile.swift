//
//  CompanionLogFile.swift
//  KidsGamesApp
//
//  The companion's decision log as a shareable `companion.jsonl` file (KG-081). The bytes are the
//  stored JSON Lines, exactly what `CompanionDecisionLog.exportJSONLines` wrote; the parent chooses
//  where it goes through the share sheet. Anonymous by construction: ids, needs and times only.
//

import Foundation
import SwiftUI

nonisolated struct CompanionLogFile: Transferable, Sendable {
    static let fileName = "companion.jsonl"

    let data: Data

    /// The one place a shared copy is written. Each share overwrites it and a memory reset deletes
    /// it, so copies of the log never pile up in the app's temporary folder.
    static var exportURL: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("companion-log", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { file in
            let url = exportURL
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }

    /// Deletes the shared copy, if one was written.
    static func removeExported() {
        try? FileManager.default.removeItem(at: exportURL)
    }
}
