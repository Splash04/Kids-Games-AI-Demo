//
//  InstalledContentPack.swift
//  KidsGamesApp
//
//  Local metadata and parent on/off state for a verified content pack stored
//  under Application Support/ContentPacks/<packID>/<version>/ (KG-121).
//  Contract: .okf/api/ios-integration.md#content-packs-flow.
//

import Foundation
import SwiftData

extension SchemaV10 {
    @Model
    final class InstalledContentPack {
        #Unique<InstalledContentPack>([\.packID])

        var packID: String = ""
        var gameID: String = "find_a_pair"
        var version: Int = 1
        var tier: String = "free"
        var sizeBytes: Int = 0
        /// Localized title dictionary `[String: String]` encoded as JSON.
        var titleJSON: Data = Data()
        /// Verified asset entries (`[InstalledPackAssetRecord]`) encoded as JSON.
        var manifestJSON: Data = Data()
        var isEnabled: Bool = true
        var installedAt: Date = Date.now

        init(
            packID: String,
            gameID: String = "find_a_pair",
            version: Int,
            tier: String,
            sizeBytes: Int,
            titleJSON: Data,
            manifestJSON: Data,
            isEnabled: Bool = true,
            installedAt: Date = .now
        ) {
            self.packID = packID
            self.gameID = gameID
            self.version = version
            self.tier = tier
            self.sizeBytes = sizeBytes
            self.titleJSON = titleJSON
            self.manifestJSON = manifestJSON
            self.isEnabled = isEnabled
            self.installedAt = installedAt
        }
    }
}

typealias InstalledContentPack = SchemaV10.InstalledContentPack
