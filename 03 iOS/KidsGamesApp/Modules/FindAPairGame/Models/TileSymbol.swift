//
//  TileSymbol.swift
//  KidsGamesApp
//
//  The set of images used on Find a Pair tiles (Feature 2). Each symbol carries a
//  human-readable name so VoiceOver can announce the hidden image — position
//  alone gives a blind player no way to identify a match.
//

import Foundation

nonisolated struct TileSymbol: Equatable, Sendable {
    /// Stable identifier when sourced from a content pack; nil for bundled SF Symbols.
    let id: String?
    /// SF Symbol name rendered on the tile face (or fallback if an image cannot be decoded).
    let systemImage: String
    /// Tint bucket, mapped to a palette color in the view layer.
    let tint: TileTint
    /// Default VoiceOver name, e.g. "Blue star".
    let accessibilityName: String
    /// Optional localized VoiceOver names keyed by BCP 47 language code.
    let accessibilityLabels: [String: String]?
    /// Optional local file URL for a downloaded content-pack image tile.
    let imageURL: URL?

    init(
        id: String? = nil,
        systemImage: String,
        tint: TileTint,
        accessibilityName: String,
        accessibilityLabels: [String: String]? = nil,
        imageURL: URL? = nil
    ) {
        self.id = id
        self.systemImage = systemImage
        self.tint = tint
        self.accessibilityName = accessibilityName
        self.accessibilityLabels = accessibilityLabels
        self.imageURL = imageURL
    }

    func localizedAccessibilityName(for languageCode: String) -> String {
        guard let accessibilityLabels, !accessibilityLabels.isEmpty else {
            return accessibilityName
        }
        let normalized = ContentPackSummary.normalizeLanguageCode(languageCode)
        return accessibilityLabels[normalized]
            ?? accessibilityLabels["ru"]
            ?? accessibilityLabels["en"]
            ?? accessibilityName
    }

    enum TileTint: String, Sendable {
        case blue, green, orange, purple, teal, pink, yellow, brown, gray, indigo
    }

    /// Ten symbols — enough for the maximum of 10 pairs per level.
    static let all: [TileSymbol] = [
        TileSymbol(
            id: "starter:balloon",
            systemImage: "balloon.fill",
            tint: .pink,
            accessibilityName: "Pink balloon",
            accessibilityLabels: ["en": "Pink balloon", "ru": "Розовый шарик"]
        ),
        TileSymbol(
            id: "starter:star",
            systemImage: "star.fill",
            tint: .yellow,
            accessibilityName: "Yellow star",
            accessibilityLabels: ["en": "Yellow star", "ru": "Жёлтая звезда"]
        ),
        TileSymbol(
            id: "starter:heart",
            systemImage: "heart.fill",
            tint: .purple,
            accessibilityName: "Purple heart",
            accessibilityLabels: ["en": "Purple heart", "ru": "Фиолетовое сердечко"]
        ),
        TileSymbol(
            id: "starter:moon",
            systemImage: "moon.fill",
            tint: .indigo,
            accessibilityName: "Blue moon",
            accessibilityLabels: ["en": "Blue moon", "ru": "Синий месяц"]
        ),
        TileSymbol(
            id: "starter:sun",
            systemImage: "sun.max.fill",
            tint: .orange,
            accessibilityName: "Orange sun",
            accessibilityLabels: ["en": "Orange sun", "ru": "Оранжевое солнышко"]
        ),
        TileSymbol(
            id: "starter:cloud",
            systemImage: "cloud.fill",
            tint: .gray,
            accessibilityName: "Gray cloud",
            accessibilityLabels: ["en": "Gray cloud", "ru": "Серое облачко"]
        ),
        TileSymbol(
            id: "starter:leaf",
            systemImage: "leaf.fill",
            tint: .green,
            accessibilityName: "Green leaf",
            accessibilityLabels: ["en": "Green leaf", "ru": "Зелёный листик"]
        ),
        TileSymbol(
            id: "starter:fish",
            systemImage: "fish.fill",
            tint: .teal,
            accessibilityName: "Teal fish",
            accessibilityLabels: ["en": "Teal fish", "ru": "Бирюзовая рыбка"]
        ),
        TileSymbol(
            id: "starter:tortoise",
            systemImage: "tortoise.fill",
            tint: .brown,
            accessibilityName: "Brown tortoise",
            accessibilityLabels: ["en": "Brown tortoise", "ru": "Коричневая черепашка"]
        ),
        TileSymbol(
            id: "starter:pawprint",
            systemImage: "pawprint.fill",
            tint: .blue,
            accessibilityName: "Blue paw print",
            accessibilityLabels: ["en": "Blue paw print", "ru": "Синий след лапки"]
        )
    ]
}

extension ContentPackService {
    /// Returns the playable Find a Pair tile pool from enabled packs with localized VoiceOver labels.
    /// Always falls back to `TileSymbol.all` if no enabled pack assets are readable on disk.
    func enabledSymbols(for languageCode: String) -> [TileSymbol] {
        var pool: [TileSymbol] = []
        if starterEnabled {
            pool.append(contentsOf: TileSymbol.all)
        }
        let fileManager = FileManager.default
        let sortedInstalled = installedByID.values.sorted { $0.packID < $1.packID }
        for pack in sortedInstalled where pack.isEnabled {
            let dir = installedAssetDirectory(packID: pack.packID, version: pack.version)
            for asset in pack.assets {
                let fileURL = dir.appendingPathComponent(asset.fileName, isDirectory: false)
                guard fileManager.fileExists(atPath: fileURL.path) else { continue }
                let label = asset.localizedLabel(for: languageCode)
                pool.append(
                    TileSymbol(
                        id: "\(pack.packID):\(asset.id)",
                        systemImage: "photo.fill",
                        tint: .teal,
                        accessibilityName: label,
                        accessibilityLabels: asset.accessibilityLabel,
                        imageURL: fileURL
                    )
                )
            }
        }
        return pool.isEmpty ? TileSymbol.all : pool
    }
}
