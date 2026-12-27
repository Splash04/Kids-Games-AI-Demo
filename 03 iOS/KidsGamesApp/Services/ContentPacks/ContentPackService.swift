//
//  ContentPackService.swift
//  KidsGamesApp
//
//  Main-actor `@Observable` facade coordinating `ContentPackStore`, SwiftData
//  persistence (`InstalledContentPack`), local unlock rules, and subscription
//  entitlement verification for Find a Pair content packs (KG-121).
//  Contract: .okf/api/ios-integration.md#content-packs-flow.
//

import Foundation
import KidsGamesAPIClient
import Observation
import SwiftData

nonisolated struct InstalledPackSnapshot: Sendable, Equatable, Identifiable {
    let packID: String
    let gameID: String
    let version: Int
    let tier: PackTier
    let sizeBytes: Int
    let title: [String: String]
    let assets: [InstalledPackAssetRecord]
    let isEnabled: Bool
    let installedAt: Date

    var id: String { packID }

    func localizedTitle(for languageCode: String) -> String {
        let normalized = ContentPackSummary.normalizeLanguageCode(languageCode)
        return title[normalized] ?? title["ru"] ?? title["en"] ?? title.values.first ?? packID
    }
}

/// Persists `InstalledContentPack` through its own `ModelContext` so a failed save
/// never disturbs other services' pending writes (mirrors `SubscriptionCache`).
struct InstalledContentPackCache {
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
    }

    func loadAll() -> [InstalledPackSnapshot] {
        let descriptor = FetchDescriptor<InstalledContentPack>(
            sortBy: [SortDescriptor(\.installedAt, order: .forward)]
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        let decoder = JSONDecoder()
        return rows.map { row in
            let title = (try? decoder.decode([String: String].self, from: row.titleJSON)) ?? [:]
            let assets = (try? decoder.decode([InstalledPackAssetRecord].self, from: row.manifestJSON)) ?? []
            return InstalledPackSnapshot(
                packID: row.packID,
                gameID: row.gameID,
                version: row.version,
                tier: PackTier(rawValue: row.tier) ?? .free,
                sizeBytes: row.sizeBytes,
                title: title,
                assets: assets,
                isEnabled: row.isEnabled,
                installedAt: row.installedAt
            )
        }
    }

    func upsert(_ payload: InstalledPackPayload, isEnabled: Bool = true) {
        let encoder = JSONEncoder()
        let titleJSON = (try? encoder.encode(payload.title)) ?? Data()
        let manifestJSON = (try? encoder.encode(payload.assets)) ?? Data()
        if let existing = row(packID: payload.packID) {
            existing.gameID = payload.gameID
            existing.version = payload.version
            existing.tier = payload.tier.rawValue
            existing.sizeBytes = payload.sizeBytes
            existing.titleJSON = titleJSON
            existing.manifestJSON = manifestJSON
            existing.isEnabled = isEnabled
            existing.installedAt = .now
        } else {
            let record = InstalledContentPack(
                packID: payload.packID,
                gameID: payload.gameID,
                version: payload.version,
                tier: payload.tier.rawValue,
                sizeBytes: payload.sizeBytes,
                titleJSON: titleJSON,
                manifestJSON: manifestJSON,
                isEnabled: isEnabled
            )
            context.insert(record)
        }
        save()
    }

    func setEnabled(_ enabled: Bool, for packID: String) {
        guard let existing = row(packID: packID) else { return }
        existing.isEnabled = enabled
        save()
    }

    private func row(packID: String) -> InstalledContentPack? {
        let descriptor = FetchDescriptor<InstalledContentPack>(
            predicate: #Predicate { $0.packID == packID }
        )
        return try? context.fetch(descriptor).first
    }

    private func save() {
        do {
            try context.save()
        } catch {
            context.rollback()
        }
    }
}

@Observable
final class ContentPackService {
    /// Starter pack toggle is kept in memory for the current store session and defaults to enabled.
    /// Starter can never be disabled when it is the only enabled pack.
    private(set) var catalog: [ContentPackSummary] = [.starter]
    private(set) var installedByID: [String: InstalledPackSnapshot] = [:]
    private(set) var starterEnabled = true
    private(set) var downloadingPackIDs: Set<String> = []
    private(set) var errorsByPackID: [String: ContentPackInstallError] = [:]

    @ObservationIgnored private let store: ContentPackStore
    @ObservationIgnored private let cache: InstalledContentPackCache
    @ObservationIgnored private let rootDirectory: URL
    @ObservationIgnored private let completedLevelsProvider: () -> Int
    @ObservationIgnored private let isSubscribedProvider: () -> Bool
    @ObservationIgnored private let transactionJWSProvider: () -> String?
    @ObservationIgnored private let isRemoteEnabledProvider: () -> Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let verifyEntitlement: @Sendable (String) async -> APIOutcome<Components.Schemas.VerifyResponse>
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    init(
        container: ModelContainer,
        api: APIService,
        remoteConfig: RemoteConfigService,
        progress: DefaultGameProgressService,
        subscription: DefaultSubscriptionService,
        rootDirectory: URL? = nil,
        now: @escaping () -> Date = { Date() },
        downloadAsset: @escaping ContentPackStore.AssetDownloader = ContentPackStore.defaultDownloadAsset
    ) {
        let resolvedRoot = rootDirectory ?? ContentPackStore.defaultRootDirectory()
        self.rootDirectory = resolvedRoot
        self.cache = InstalledContentPackCache(container: container)
        self.store = ContentPackStore(
            rootDirectory: resolvedRoot,
            fetchCatalog: { await api.listPacks(game: .find_a_pair) },
            fetchManifest: { packID, version, token in
                await api.downloadPack(packId: packID, version: version, entitlementToken: token)
            },
            downloadAsset: downloadAsset
        )
        self.completedLevelsProvider = {
            max(0, progress.progress(for: .findAPair).currentLevel - 1)
        }
        self.isSubscribedProvider = { subscription.isSubscriptionActive }
        self.transactionJWSProvider = { subscription.currentTransactionJWS() }
        self.isRemoteEnabledProvider = { remoteConfig.snapshot.config.features.contentPacks }
        self.now = now
        self.verifyEntitlement = { jws in await api.verifyEntitlement(transactionJWS: jws) }
        reloadInstalledFromCache()
    }

    init(
        container: ModelContainer,
        store: ContentPackStore,
        rootDirectory: URL,
        completedLevelsProvider: @escaping () -> Int,
        isSubscribedProvider: @escaping () -> Bool,
        transactionJWSProvider: @escaping () -> String?,
        isRemoteEnabledProvider: @escaping () -> Bool = { true },
        now: @escaping () -> Date = { Date() },
        verifyEntitlement: @escaping @Sendable (String) async -> APIOutcome<Components.Schemas.VerifyResponse>
    ) {
        self.rootDirectory = rootDirectory
        self.cache = InstalledContentPackCache(container: container)
        self.store = store
        self.completedLevelsProvider = completedLevelsProvider
        self.isSubscribedProvider = isSubscribedProvider
        self.transactionJWSProvider = transactionJWSProvider
        self.isRemoteEnabledProvider = isRemoteEnabledProvider
        self.now = now
        self.verifyEntitlement = verifyEntitlement
        reloadInstalledFromCache()
    }

    func isSeasonallyFree(_ pack: ContentPackSummary) -> Bool {
        pack.freeWindow?.isActive(at: now()) ?? false
    }

    func catalogSections() -> [(section: ContentPackCatalogSection, packs: [ContentPackSummary])] {
        ContentPackSummary.groupCatalog(catalog, at: now())
    }

    var completedFindAPairLevels: Int {
        completedLevelsProvider()
    }

    var isSubscribed: Bool {
        isSubscribedProvider()
    }

    func loadCached() async {
        reloadInstalledFromCache()
        catalog = await store.loadCachedCatalog()
    }

    func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshCatalog()
        }
    }

    func refreshCatalog() async {
        let updated = await store.refreshCatalog(remoteEnabled: isRemoteEnabledProvider())
        guard !Task.isCancelled else { return }
        catalog = updated
    }

    func isInstalled(_ packID: String) -> Bool {
        if packID == ContentPackSummary.starterID { return true }
        return installedByID[packID] != nil
    }

    func isEnabled(_ packID: String) -> Bool {
        if packID == ContentPackSummary.starterID { return starterEnabled }
        return installedByID[packID]?.isEnabled ?? false
    }

    func isUnlocked(_ pack: ContentPackSummary) -> Bool {
        if pack.isBundled { return true }
        return pack.unlock.isSatisfied(completedLevels: completedFindAPairLevels)
    }

    func enabledPackCount() -> Int {
        var count = starterEnabled ? 1 : 0
        count += installedByID.values.filter(\.isEnabled).count
        return count
    }

    /// Starter (and any other pack) cannot be disabled when it is the only enabled pack.
    func canDisable(_ packID: String) -> Bool {
        guard isEnabled(packID) else { return true }
        return enabledPackCount() > 1
    }

    func setEnabled(_ enabled: Bool, for packID: String) {
        if !enabled && !canDisable(packID) {
            return
        }
        if packID == ContentPackSummary.starterID {
            starterEnabled = enabled
            return
        }
        guard installedByID[packID] != nil else { return }
        cache.setEnabled(enabled, for: packID)
        reloadInstalledFromCache()
    }

    @discardableResult
    func download(_ pack: ContentPackSummary) async -> Bool {
        guard !pack.isBundled, !downloadingPackIDs.contains(pack.id) else {
            return false
        }
        if pack.tier == .free && !isUnlocked(pack) {
            return false
        }

        downloadingPackIDs.insert(pack.id)
        errorsByPackID[pack.id] = nil
        defer { downloadingPackIDs.remove(pack.id) }

        var token: String?
        if pack.tier == .premium && !isSeasonallyFree(pack) {
            guard isSubscribed else {
                errorsByPackID[pack.id] = .entitlementRequired
                return false
            }
            guard let jws = transactionJWSProvider() else {
                errorsByPackID[pack.id] = .entitlementRequired
                return false
            }
            switch await verifyEntitlement(jws) {
            case let .ok(response):
                token = response.entitlementToken
            case let .unavailable(reason):
                errorsByPackID[pack.id] = .apiUnavailable(reason)
                return false
            }
        }

        switch await store.install(pack: pack, entitlementToken: token) {
        case let .success(payload):
            let keepEnabled = installedByID[payload.packID]?.isEnabled ?? true
            cache.upsert(payload, isEnabled: keepEnabled)
            reloadInstalledFromCache()
            return true
        case let .failure(error):
            errorsByPackID[pack.id] = error
            return false
        }
    }

    func installedAssetDirectory(packID: String, version: Int) -> URL {
        ContentPackStore.defaultAssetDirectory(
            packID: packID,
            version: version,
            rootDirectory: rootDirectory
        )
    }

    /// Formats a byte count cleanly for parent settings display.
    static func formattedSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func reloadInstalledFromCache() {
        let items = cache.loadAll()
        installedByID = Dictionary(uniqueKeysWithValues: items.map { ($0.packID, $0) })
    }
}
