//
//  ContentPackTests.swift
//  KidsGamesAppTests
//
//  Covers local unlock rules, SHA-256 verification, interrupted installs leaving no
//  partial pack, backup exclusion, path validation, enable/disable toggles (starter
//  protected when sole enabled pack), subscription JWS verification, seasonal free
//  windows (KG-135), and localized VoiceOver labels for Find a Pair content packs (KG-121).
//

import Foundation
import KidsGamesAPIClient
@testable import KidsGamesApp
import SwiftData
import Testing

private nonisolated enum PackTestFixture {
    static let expiresAt = Date(timeIntervalSince1970: 1_800_000_600)

    static func makeTempRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kg-pack-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func sha256(_ data: Data) -> String {
        ContentPackStore.sha256Hex(of: data)
    }

    static func makePack(
        id: String = "garden-friends",
        tier: PackTier = .free,
        unlock: PackUnlockRule = .levelsCompleted(5),
        freeWindow: PackFreeWindow? = nil
    ) -> ContentPackSummary {
        ContentPackSummary(
            id: id,
            version: 1,
            title: ["en": "Garden Friends", "ru": "Друзья сада"],
            tier: tier,
            unlock: unlock,
            productId: tier == .premium ? StoreConfiguration.monthlyProductID : nil,
            productIds: tier == .premium ? StoreConfiguration.productIDs : nil,
            freeWindow: freeWindow,
            assetCount: 1,
            sizeBytes: 12,
            thumbnailPath: "\(id)/thumb.png"
        )
    }

    static func makeManifest(
        packID: String,
        assetID: String = "bee",
        sha256: String,
        url: String = "https://example.supabase.co/storage/v1/object/sign/content-packs/garden-friends/1/bee.png?token=abc"
    ) -> Components.Schemas.PackManifest {
        Components.Schemas.PackManifest(
            packId: packID,
            version: 1,
            expiresAt: expiresAt,
            assets: [
                .init(
                    id: assetID,
                    url: url,
                    sha256: sha256,
                    sizeBytes: 12,
                    accessibilityLabel: .init(additionalProperties: [
                        "en": "Gentle bee",
                        "ru": "Добрая пчёлка"
                    ])
                )
            ]
        )
    }

    static func makeURL(scheme: String, host: String, port: Int? = nil, path: String) -> String {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = port
        components.path = path
        return components.string ?? ""
    }
}

struct ContentPackStoreTests {
    @Test func unlockRuleAndCatalogMerge() {
        let rule = PackUnlockRule.levelsCompleted(5)
        #expect(!rule.isSatisfied(completedLevels: 0))
        #expect(!rule.isSatisfied(completedLevels: 4))
        #expect(rule.isSatisfied(completedLevels: 5))
        #expect(PackUnlockRule.none.isSatisfied(completedLevels: 0))

        let remote = [
            ContentPackSummary.starter,
            PackTestFixture.makePack(id: "garden-friends"),
            PackTestFixture.makePack(id: "ocean-premium", tier: .premium, unlock: .none)
        ]
        let merged = ContentPackStore.mergeCatalog(remote: remote)
        #expect(merged.map(\.id) == ["starter", "garden-friends", "ocean-premium"])
        #expect(merged.first?.isBundled == true)
    }

    @Test func pathValidationRejectsTraversalAndUnsafeURLs() {
        #expect(ContentPackStore.isValidPackID("garden-friends"))
        #expect(!ContentPackStore.isValidPackID("../etc"))
        #expect(!ContentPackStore.isValidPackID("Bad_ID"))
        #expect(ContentPackStore.isValidAssetID("bee"))
        #expect(!ContentPackStore.isValidAssetID("../bee"))
        #expect(!ContentPackStore.isValidAssetID("a/b"))

        let httpsURL = PackTestFixture.makeURL(scheme: "https", host: "example.supabase.co", path: "/file.png")
        let localURL = PackTestFixture.makeURL(scheme: "http", host: "127.0.0.1", port: 54321, path: "/file.png")
        let insecureRemote = PackTestFixture.makeURL(scheme: "http", host: "example.supabase.co", path: "/file.png")
        #expect(ContentPackStore.validatedDownloadURL(httpsURL) != nil)
        #expect(ContentPackStore.validatedDownloadURL(localURL) != nil)
        #expect(ContentPackStore.validatedDownloadURL(insecureRemote) == nil)
    }

    @Test func hashMismatchLeavesNothingInstalled() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let manifest = PackTestFixture.makeManifest(packID: "garden-friends", sha256: String(repeating: "0", count: 64))
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { _, _, _ in .ok(manifest) },
            downloadAsset: { _ in Data("valid-png-bytes".utf8) }
        )

        let result = await store.install(pack: PackTestFixture.makePack(), entitlementToken: String?.none)
        if case .failure(.hashMismatch(assetID: "bee")) = result {} else {
            Issue.record("Expected hashMismatch(bee), got \(result)")
        }
        let installedDir = await store.versionDirectory(packID: "garden-friends", version: 1)
        #expect(!FileManager.default.fileExists(atPath: installedDir.path))
    }

    @Test func interruptedInstallLeavesNoPartialPackAndCleansTemp() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let bytes = Data("asset-one-data".utf8)
        let digest = PackTestFixture.sha256(bytes)
        let label = Components.Schemas.LocalizedText(additionalProperties: ["en": "Item", "ru": "Картинка"])
        let manifest = Components.Schemas.PackManifest(
            packId: "garden-friends",
            version: 1,
            expiresAt: PackTestFixture.expiresAt,
            assets: [
                .init(id: "bee", url: "https://example.supabase.co/1.png", sha256: digest, sizeBytes: bytes.count, accessibilityLabel: label),
                .init(id: "tulip", url: "https://example.supabase.co/2.png", sha256: digest, sizeBytes: bytes.count, accessibilityLabel: label)
            ]
        )
        let counter = CallCounter()
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { _, _, _ in .ok(manifest) },
            downloadAsset: { _ in
                if await counter.next() == 2 { throw URLError(.networkConnectionLost) }
                return bytes
            }
        )

        let result = await store.install(pack: PackTestFixture.makePack(), entitlementToken: String?.none)
        if case .failure(.downloadFailed) = result {} else {
            Issue.record("Expected downloadFailed, got \(result)")
        }
        let installedDir = await store.versionDirectory(packID: "garden-friends", version: 1)
        #expect(!FileManager.default.fileExists(atPath: installedDir.path))
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(".tmp").path)) ?? []
        #expect(leftovers.isEmpty)
    }

    @Test func successfulInstallExcludesFromBackupAndVerifiesFiles() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let bytes = Data("good-image-bytes".utf8)
        let manifest = PackTestFixture.makeManifest(packID: "garden-friends", sha256: PackTestFixture.sha256(bytes))
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { _, _, _ in .ok(manifest) },
            downloadAsset: { _ in bytes }
        )

        let payload = try await store.install(pack: PackTestFixture.makePack(), entitlementToken: nil).get()
        #expect(payload.packID == "garden-friends")
        #expect(try payload.installedDirectory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try Data(contentsOf: payload.installedDirectory.appendingPathComponent(payload.assets[0].fileName)) == bytes)

        // Re-installing the same version replaces cleanly via backup swap
        let updated = try await store.install(pack: PackTestFixture.makePack(), entitlementToken: nil).get()
        #expect(updated.version == 1)
    }

    @Test func catalogCachingRefreshAndInvalidInstallGuards() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(3600)
        let schemaPack = Components.Schemas.PackSummary(
            id: "winter-pack",
            game: .find_a_pair,
            version: 1,
            title: .init(additionalProperties: ["en": "Winter", "ru": "Зима"]),
            tier: .premium,
            unlock: .levelsCompleted(.init(_type: .levelsCompleted, value: 5)),
            productId: StoreConfiguration.monthlyProductID,
            productIds: StoreConfiguration.productIDs,
            freeWindow: .init(start: start, end: end),
            assetCount: 1,
            sizeBytes: 12,
            thumbnailPath: "winter-pack/thumb.png"
        )
        let mapped = ContentPackSummary(from: schemaPack)
        #expect(mapped.unlock.requiredLevels == 5)
        #expect(mapped.localizedTitle(for: "ru") == "Зима")
        #expect(mapped.freeWindow?.isActive(at: start) == true)

        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .ok(.init(packs: [schemaPack])) },
            fetchManifest: { _, _, _ in .unavailable(.unauthorized) },
            downloadAsset: { _ in Data() }
        )
        #expect(await store.loadCachedCatalog().map(\.id) == ["starter"])
        #expect(await store.refreshCatalog(remoteEnabled: false).map(\.id) == ["starter"])
        #expect(await store.refreshCatalog(remoteEnabled: true).map(\.id) == ["starter", "winter-pack"])
        #expect(await store.loadCachedCatalog().map(\.id) == ["starter", "winter-pack"])

        let badID = PackTestFixture.makePack(id: "../bad")
        if case .failure(.invalidPackID) = await store.install(pack: badID, entitlementToken: nil) {} else {
            Issue.record("Expected invalidPackID")
        }
        if case .failure(.entitlementRequired) = await store.install(pack: PackTestFixture.makePack(), entitlementToken: nil) {} else {
            Issue.record("Expected entitlementRequired")
        }
    }
}

struct ContentPackServiceTests {
    @MainActor
    @Test func serviceEnforcesUnlockTogglesAndLocalizedVoiceOver() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let container = try KidsGamesStore.makeContainer(inMemoryName: "content-pack-unlock-test")

        let bytes = Data("garden-bee-png".utf8)
        let gardenPack = PackTestFixture.makePack(id: "garden-friends", tier: .free, unlock: .levelsCompleted(5))
        var completedLevels = 4
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { packID, _, _ in .ok(PackTestFixture.makeManifest(packID: packID, sha256: PackTestFixture.sha256(bytes))) },
            downloadAsset: { _ in bytes }
        )
        let service = ContentPackService(
            container: container,
            store: store,
            rootDirectory: root,
            completedLevelsProvider: { completedLevels },
            isSubscribedProvider: { false },
            transactionJWSProvider: { nil },
            verifyEntitlement: { _ in .unavailable(.unauthorized) }
        )

        #expect(!service.canDisable(ContentPackSummary.starterID))
        service.setEnabled(false, for: ContentPackSummary.starterID)
        #expect(service.isEnabled(ContentPackSummary.starterID))
        #expect(await service.download(gardenPack) == false)

        completedLevels = 5
        #expect(await service.download(gardenPack) == true)
        service.setEnabled(false, for: ContentPackSummary.starterID)
        #expect(!service.isEnabled(ContentPackSummary.starterID))
        #expect(!service.canDisable("garden-friends"))
        #expect(service.enabledSymbols(for: "ru").first?.localizedAccessibilityName(for: "ru") == "Добрая пчёлка")
        #expect(service.enabledSymbols(for: "en").first?.localizedAccessibilityName(for: "en") == "Gentle bee")
        withExtendedLifetime(container) {}
    }

    @MainActor
    @Test func premiumPackRequiresSubscriptionAndVerifiesJWS() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let container = try KidsGamesStore.makeContainer(inMemoryName: "content-pack-premium-test")

        let bytes = Data("ocean-whale-png".utf8)
        let oceanPack = PackTestFixture.makePack(id: "ocean-premium", tier: .premium, unlock: .none)
        var subscribed = false
        var jws: String?
        let recorder = VerifyRecorder()
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { packID, _, token in
                guard token == "tok-123" else { return .unavailable(.unauthorized) }
                return .ok(PackTestFixture.makeManifest(packID: packID, assetID: "whale", sha256: PackTestFixture.sha256(bytes)))
            },
            downloadAsset: { _ in bytes }
        )
        let service = ContentPackService(
            container: container,
            store: store,
            rootDirectory: root,
            completedLevelsProvider: { 0 },
            isSubscribedProvider: { subscribed },
            transactionJWSProvider: { jws },
            verifyEntitlement: { incoming in
                await recorder.record(incoming)
                return .ok(.init(entitlementToken: "tok-123", productIds: [StoreConfiguration.monthlyProductID], expiresAt: PackTestFixture.expiresAt))
            }
        )

        #expect(await service.download(oceanPack) == false)
        #expect(await recorder.received.isEmpty)
        subscribed = true
        jws = "header.payload.signature"
        #expect(await service.download(oceanPack) == true)
        #expect(await recorder.received == ["header.payload.signature"])
        #expect(service.isInstalled("ocean-premium"))
        #expect(service.installedByID["ocean-premium"]?.localizedTitle(for: "ru") == "Друзья сада")
        #expect(await service.download(oceanPack) == true)
        #expect(!ContentPackService.formattedSize(1024).isEmpty)
        await service.loadCached()
        await service.refreshCatalog()
        #expect(!service.catalogSections().isEmpty)
        withExtendedLifetime(container) {}
    }

    @MainActor
    @Test func seasonalFreeWindowGroupsDownloadsAndRetainsAfterExpiry() async throws {
        let root = try PackTestFixture.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let container = try KidsGamesStore.makeContainer(inMemoryName: "content-pack-seasonal-test")

        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(7 * 86_400)
        var currentTime = start.addingTimeInterval(3600)
        let seasonalPack = PackTestFixture.makePack(
            id: "winter-seasonal",
            tier: .premium,
            unlock: .none,
            freeWindow: PackFreeWindow(start: start, end: end)
        )
        let paidPack = PackTestFixture.makePack(id: "ocean-premium", tier: .premium, unlock: .none)
        #expect(ContentPackSummary.groupCatalog([.starter, seasonalPack, paidPack], at: currentTime).map(\.section)
            == [.seasonalFree, .starterAndFree, .subscription])
        #expect(ContentPackSummary.groupCatalog([.starter, seasonalPack, paidPack], at: end).map(\.section)
            == [.starterAndFree, .subscription])

        let bytes = Data("snow-png".utf8)
        let recorder = VerifyRecorder()
        let store = ContentPackStore(
            rootDirectory: root,
            fetchCatalog: { .unavailable(.notConfigured) },
            fetchManifest: { packID, _, _ in
                .ok(PackTestFixture.makeManifest(packID: packID, assetID: "snowflake", sha256: PackTestFixture.sha256(bytes)))
            },
            downloadAsset: { _ in bytes }
        )
        let service = ContentPackService(
            container: container,
            store: store,
            rootDirectory: root,
            completedLevelsProvider: { 0 },
            isSubscribedProvider: { false },
            transactionJWSProvider: { nil },
            now: { currentTime },
            verifyEntitlement: { incoming in
                await recorder.record(incoming)
                return .unavailable(.unauthorized)
            }
        )

        #expect(await service.download(seasonalPack) == true)
        #expect(await recorder.received.isEmpty)
        currentTime = end.addingTimeInterval(3600)
        #expect(!service.isSeasonallyFree(seasonalPack))
        #expect(service.isEnabled("winter-seasonal"))
        #expect(service.enabledSymbols(for: "ru").contains { $0.id == "winter-seasonal:snowflake" })
        withExtendedLifetime(container) {}
    }

    @Test func starterTileSymbolsCarryLocalizedLabels() {
        #expect(TileSymbol.all.count == 10)
        for symbol in TileSymbol.all {
            let ru = symbol.localizedAccessibilityName(for: "ru")
            let en = symbol.localizedAccessibilityName(for: "en")
            #expect(!ru.isEmpty && !en.isEmpty && ru != en)
        }
    }

    @MainActor
    @Test func findAPairTopsUpShortPackPoolsToMeetLevelPairCount() {
        let smallPool = [
            TileSymbol(id: "custom:1", systemImage: "photo", tint: .teal, accessibilityName: "One"),
            TileSymbol(id: "custom:2", systemImage: "photo", tint: .teal, accessibilityName: "Two"),
            TileSymbol(id: "custom:3", systemImage: "photo", tint: .teal, accessibilityName: "Three")
        ]
        let logic = FindAPairGameLogic()
        var rng = SeededGenerator(seed: 42)
        logic.startLevel(6, symbols: smallPool, using: &rng)
        #expect(logic.pairCount == 7)
        #expect(logic.tiles.count == 14)
        #expect(Set(logic.tiles.compactMap(\.symbol.id)).count == 7)
    }
}

private actor CallCounter {
    private var count = 0
    func next() -> Int {
        count += 1
        return count
    }
}

private actor VerifyRecorder {
    private(set) var received: [String] = []
    func record(_ value: String) {
        received.append(value)
    }
}
