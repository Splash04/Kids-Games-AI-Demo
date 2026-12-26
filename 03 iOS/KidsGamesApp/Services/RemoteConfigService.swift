//
//  RemoteConfigService.swift
//  KidsGamesApp
//
//  Consumes `/config` with bundled defaults, Application Support caching (honored
//  up to 30 days offline), game kill-switch flags, and a parent-only minimum
//  supported version check (KG-120). Child-facing UI never displays network state.
//

import Combine
import Foundation
import KidsGamesAPIClient
import Observation
import UIKit

nonisolated struct RemoteConfigData: Codable, Sendable, Equatable {
    struct Features: Codable, Sendable, Equatable {
        var contentPacks: Bool
        var parentInsights: Bool
    }

    var minimumSupportedVersion: String
    var ttlSeconds: Int
    var features: Features
    var disabledGames: Set<String>

    init(
        minimumSupportedVersion: String,
        ttlSeconds: Int,
        features: Features,
        disabledGames: Set<String>
    ) {
        self.minimumSupportedVersion = minimumSupportedVersion
        self.ttlSeconds = ttlSeconds
        self.features = features
        self.disabledGames = disabledGames
    }

    init(from schema: Components.Schemas.RemoteConfig) {
        self.minimumSupportedVersion = schema.minimumSupportedVersion
        self.ttlSeconds = min(max(60, schema.ttlSeconds), Int(RemoteConfigStore.maxOfflineAgeSeconds))
        self.features = Features(
            contentPacks: schema.features.contentPacks,
            parentInsights: schema.features.parentInsights
        )
        self.disabledGames = Set(
            schema.games.additionalProperties.compactMap { id, availability in
                availability.enabled ? nil : id
            }
        )
    }

    func isGameEnabled(_ gameID: String) -> Bool {
        !disabledGames.contains(gameID)
    }
}

nonisolated enum DefaultRemoteConfig {
    static let bundled = RemoteConfigData(
        minimumSupportedVersion: "1.0.0",
        ttlSeconds: 3600,
        features: .init(contentPacks: true, parentInsights: false),
        disabledGames: []
    )
}

nonisolated enum SemVer {
    private struct Version: Comparable {
        let major: Int
        let minor: Int
        let patch: Int

        static func < (lhs: Version, rhs: Version) -> Bool {
            if lhs.major != rhs.major { return lhs.major < rhs.major }
            if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
            return lhs.patch < rhs.patch
        }
    }

    /// Returns true when `current` is strictly older than `minimum`.
    /// Unparseable strings return `false` so malformed server config never locks out or nags parents.
    static func isVersion(_ current: String, below minimum: String) -> Bool {
        guard let lhs = parse(current), let rhs = parse(minimum) else {
            return false
        }
        return lhs < rhs
    }

    private static func parse(_ raw: String) -> Version? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]), major >= 0,
              let minor = Int(parts[1]), minor >= 0,
              let patch = Int(parts[2]), patch >= 0 else {
            return nil
        }
        return Version(major: major, minor: minor, patch: patch)
    }
}

private nonisolated struct CachedRemoteConfig: Codable, Sendable {
    let config: RemoteConfigData
    let fetchedAt: Date
}

@Observable
final class RemoteConfigSnapshot {
    private(set) var config: RemoteConfigData
    let appVersion: String

    init(config: RemoteConfigData = DefaultRemoteConfig.bundled, appVersion: String = RemoteConfigService.bundleAppVersion()) {
        self.config = config
        self.appVersion = appVersion
    }

    var needsUpdateNotice: Bool {
        SemVer.isVersion(appVersion, below: config.minimumSupportedVersion)
    }

    func isGameEnabled(_ gameID: GameID) -> Bool {
        config.isGameEnabled(gameID.rawValue)
    }

    func visibleGames(from catalog: [GameInfo]) -> [GameInfo] {
        catalog.filter { isGameEnabled($0.id) }
    }

    func apply(_ newConfig: RemoteConfigData) {
        config = newConfig
    }
}

actor RemoteConfigStore {
    static let maxOfflineAgeSeconds: TimeInterval = 30 * 24 * 60 * 60

    private let cacheURL: URL?
    private let fetcher: @Sendable (String) async -> APIOutcome<Components.Schemas.RemoteConfig>
    private let now: @Sendable () -> Date
    private let appVersion: String

    private var cached: CachedRemoteConfig?
    private var generation: UInt64 = 0

    init(
        cacheURL: URL? = RemoteConfigStore.defaultCacheURL(),
        appVersion: String = RemoteConfigService.bundleAppVersion(),
        now: @escaping @Sendable () -> Date = { Date() },
        fetcher: @escaping @Sendable (String) async -> APIOutcome<Components.Schemas.RemoteConfig>
    ) {
        self.cacheURL = cacheURL
        self.appVersion = appVersion
        self.now = now
        self.fetcher = fetcher
        self.cached = Self.loadCache(from: cacheURL, now: now())
    }

    func currentConfig() -> RemoteConfigData {
        guard let cached, isWithinMaxOfflineAge(cached.fetchedAt) else {
            return DefaultRemoteConfig.bundled
        }
        return cached.config
    }

    /// Returns updated config when a fetch succeeded or when falling back after cache expiry;
    /// returns the current valid config when still inside TTL, offline, cancelled, or superseded.
    func refresh(force: Bool = false) async -> RemoteConfigData {
        await refreshIfCurrent(force: force) ?? currentConfig()
    }

    /// Returns the new config only when this request finished without being cancelled or superseded.
    func refreshIfCurrent(force: Bool = false) async -> RemoteConfigData? {
        let timestamp = now()
        if !force, let cached, isFresh(cached, at: timestamp) {
            return cached.config
        }
        generation &+= 1
        let requestID = generation
        let outcome = await fetcher(appVersion)
        // Drop cancelled or out-of-order responses so older fetches never overwrite newer config.
        guard !Task.isCancelled, requestID == generation else {
            return nil
        }
        guard case let .ok(remote) = outcome else {
            return currentConfig()
        }
        let data = RemoteConfigData(from: remote)
        let entry = CachedRemoteConfig(config: data, fetchedAt: now())
        cached = entry
        saveCache(entry)
        return data
    }

    private func isFresh(_ entry: CachedRemoteConfig, at timestamp: Date) -> Bool {
        let age = timestamp.timeIntervalSince(entry.fetchedAt)
        return age >= 0 && age < TimeInterval(entry.config.ttlSeconds)
    }

    private func isWithinMaxOfflineAge(_ fetchedAt: Date) -> Bool {
        let age = now().timeIntervalSince(fetchedAt)
        return age >= 0 && age <= Self.maxOfflineAgeSeconds
    }

    private static func loadCache(from url: URL?, now: Date) -> CachedRemoteConfig? {
        guard let url, let raw = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let entry = try? decoder.decode(CachedRemoteConfig.self, from: raw) else {
            // Corrupt cache is ignored silently; bundled defaults stay active.
            return nil
        }
        let age = now.timeIntervalSince(entry.fetchedAt)
        guard age >= 0, age <= maxOfflineAgeSeconds else {
            return nil
        }
        return entry
    }

    private func saveCache(_ entry: CachedRemoteConfig) {
        guard let cacheURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entry) else { return }
        let directory = cacheURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: cacheURL, options: [.atomic])
    }

    static func defaultCacheURL() -> URL? {
        let base = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base?.appendingPathComponent("RemoteConfig/remote-config.json", isDirectory: false)
    }
}

final class RemoteConfigService {
    let snapshot: RemoteConfigSnapshot
    private let store: RemoteConfigStore
    private var cancellables = Set<AnyCancellable>()
    private var refreshTask: Task<Void, Never>?

    init(
        api: APIService,
        cacheURL: URL? = RemoteConfigStore.defaultCacheURL(),
        appVersion: String = RemoteConfigService.bundleAppVersion(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let store = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: appVersion,
            now: now,
            fetcher: { version in await api.getConfig(appVersion: version) }
        )
        self.store = store
        self.snapshot = RemoteConfigSnapshot(config: DefaultRemoteConfig.bundled, appVersion: appVersion)
    }

    func loadCached() async {
        let config = await store.currentConfig()
        snapshot.apply(config)
    }

    func refresh(force: Bool = false) async {
        guard let config = await store.refreshIfCurrent(force: force), !Task.isCancelled else {
            return
        }
        snapshot.apply(config)
    }

    /// Observes `UIApplication.didBecomeActiveNotification` through `sinkConcurrent`
    /// so the callback never relies on implicit `@MainActor` executor assertions.
    func startObservingForeground() {
        guard cancellables.isEmpty else { return }
        NotificationCenter.default
            .publisher(for: UIApplication.didBecomeActiveNotification)
            .sinkConcurrent { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.scheduleRefresh()
                }
            }
            .store(in: &cancellables)
    }

    func stopObservingForeground() {
        cancellables.removeAll()
        refreshTask?.cancel()
        refreshTask = nil
    }

    func scheduleRefresh(force: Bool = false) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refresh(force: force)
        }
    }

    nonisolated static func bundleAppVersion(_ bundle: Bundle = .main) -> String {
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return short?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? (short ?? "1.0.0") : "1.0.0"
    }
}
