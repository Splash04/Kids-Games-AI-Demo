//
//  ContentPackModels.swift
//  KidsGamesApp
//
//  Value types for Find a Pair content packs: bundled starter pack, catalog entries,
//  verified installed asset records, and local unlock evaluation (KG-121).
//  Contract: .okf/api/ios-integration.md#content-packs-flow.
//

import Foundation
import KidsGamesAPIClient

nonisolated enum PackTier: String, Codable, Sendable, Equatable {
    case free
    case premium
}

nonisolated enum PackUnlockRule: Codable, Sendable, Equatable {
    case none
    case levelsCompleted(Int)

    func isSatisfied(completedLevels: Int) -> Bool {
        switch self {
        case .none:
            true
        case let .levelsCompleted(required):
            completedLevels >= required
        }
    }

    var requiredLevels: Int? {
        if case let .levelsCompleted(value) = self { return value }
        return nil
    }
}

nonisolated struct PackFreeWindow: Codable, Sendable, Equatable {
    let start: Date
    let end: Date

    func isActive(at now: Date) -> Bool {
        end > start && now >= start && now < end
    }
}

nonisolated enum ContentPackCatalogSection: String, Sendable, Equatable, CaseIterable, Identifiable {
    case seasonalFree
    case starterAndFree
    case subscription

    var id: String { rawValue }
}

nonisolated struct ContentPackSummary: Codable, Sendable, Equatable, Identifiable {
    static let starterID = "starter"

    let id: String
    let game: String
    let version: Int
    let title: [String: String]
    let tier: PackTier
    let unlock: PackUnlockRule
    let productId: String?
    let productIds: [String]?
    let freeWindow: PackFreeWindow?
    let assetCount: Int
    let sizeBytes: Int
    let thumbnailPath: String
    let isBundled: Bool

    init(
        id: String,
        game: String = "find_a_pair",
        version: Int,
        title: [String: String],
        tier: PackTier,
        unlock: PackUnlockRule,
        productId: String? = nil,
        productIds: [String]? = nil,
        freeWindow: PackFreeWindow? = nil,
        assetCount: Int,
        sizeBytes: Int,
        thumbnailPath: String,
        isBundled: Bool = false
    ) {
        self.id = id
        self.game = game
        self.version = version
        self.title = title
        self.tier = tier
        self.unlock = unlock
        self.productId = productId
        self.productIds = productIds
        self.freeWindow = freeWindow
        self.assetCount = assetCount
        self.sizeBytes = sizeBytes
        self.thumbnailPath = thumbnailPath
        self.isBundled = isBundled
    }

    init(from schema: Components.Schemas.PackSummary) {
        self.id = schema.id
        self.game = schema.game.rawValue
        self.version = schema.version
        self.title = schema.title.additionalProperties
        self.tier = schema.tier == .premium ? .premium : .free
        switch schema.unlock {
        case .none:
            self.unlock = .none
        case let .levelsCompleted(rule):
            self.unlock = .levelsCompleted(rule.value)
        }
        self.productId = schema.productId
        self.productIds = schema.productIds
        self.freeWindow = schema.freeWindow.map { PackFreeWindow(start: $0.start, end: $0.end) }
        self.assetCount = schema.assetCount
        self.sizeBytes = schema.sizeBytes
        self.thumbnailPath = schema.thumbnailPath
        self.isBundled = false
    }

    static func groupCatalog(
        _ packs: [ContentPackSummary],
        at now: Date
    ) -> [(section: ContentPackCatalogSection, packs: [ContentPackSummary])] {
        var seasonal: [ContentPackSummary] = []
        var free: [ContentPackSummary] = []
        var subscription: [ContentPackSummary] = []

        for pack in packs {
            if pack.tier == .premium, let window = pack.freeWindow, window.isActive(at: now) {
                seasonal.append(pack)
            } else if pack.tier == .premium {
                subscription.append(pack)
            } else {
                free.append(pack)
            }
        }

        var groups: [(section: ContentPackCatalogSection, packs: [ContentPackSummary])] = []
        if !seasonal.isEmpty { groups.append((.seasonalFree, seasonal)) }
        if !free.isEmpty { groups.append((.starterAndFree, free)) }
        if !subscription.isEmpty { groups.append((.subscription, subscription)) }
        return groups
    }

    func localizedTitle(for languageCode: String) -> String {
        let normalized = Self.normalizeLanguageCode(languageCode)
        return title[normalized] ?? title["ru"] ?? title["en"] ?? title.values.first ?? id
    }

    static func normalizeLanguageCode(_ raw: String) -> String {
        let lower = raw.lowercased()
        if let prefix = lower.split(whereSeparator: { $0 == "-" || $0 == "_" }).first {
            return String(prefix)
        }
        return lower
    }

    /// Bundled offline starter pack representing the existing `TileSymbol.all` set without changing gameplay.
    static let starter = ContentPackSummary(
        id: starterID,
        game: "find_a_pair",
        version: 1,
        title: [
            "ru": "Базовый набор",
            "en": "Starter Pack",
            "es": "Paquete inicial",
            "fr": "Pack de départ",
            "de": "Starter-Paket",
            "pt": "Pacote inicial"
        ],
        tier: .free,
        unlock: .none,
        productId: nil,
        assetCount: 10,
        sizeBytes: 0,
        thumbnailPath: "starter/thumb.png",
        isBundled: true
    )
}

nonisolated struct InstalledPackAssetRecord: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let fileName: String
    let sha256: String
    let sizeBytes: Int
    let accessibilityLabel: [String: String]

    func localizedLabel(for languageCode: String) -> String {
        let normalized = ContentPackSummary.normalizeLanguageCode(languageCode)
        return accessibilityLabel[normalized]
            ?? accessibilityLabel["ru"]
            ?? accessibilityLabel["en"]
            ?? accessibilityLabel.values.first
            ?? id
    }
}

nonisolated struct InstalledPackPayload: Sendable, Equatable {
    let packID: String
    let gameID: String
    let version: Int
    let tier: PackTier
    let sizeBytes: Int
    let title: [String: String]
    let assets: [InstalledPackAssetRecord]
    let installedDirectory: URL
}

nonisolated enum ContentPackInstallError: Error, Sendable, Equatable {
    case invalidPackID
    case invalidAssetID
    case invalidAssetURL
    case downloadFailed
    case hashMismatch(assetID: String)
    case entitlementRequired
    case apiUnavailable(APIUnavailableReason)
    case fileSystemError
}
