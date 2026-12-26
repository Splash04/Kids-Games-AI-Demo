//
//  RemoteConfigServiceTests.swift
//  KidsGamesAppTests
//
//  Covers RemoteConfigStore caching/TTL/expiry, corrupt cache recovery,
//  disabled-game menu filtering, SemVer comparison, and sinkConcurrent on a
//  background publisher (KG-120).
//

import Combine
import Foundation
import KidsGamesAPIClient
@testable import KidsGamesApp
import Synchronization
import Testing
import UIKit

private nonisolated final class TestClock: Sendable {
    private let current: Mutex<Date>

    init(_ start: Date) {
        current = Mutex(start)
    }

    func now() -> Date {
        current.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

private nonisolated final class FetchCounter: Sendable {
    private let count = Mutex(0)
    private let response: Mutex<APIOutcome<Components.Schemas.RemoteConfig>>

    init(_ initial: APIOutcome<Components.Schemas.RemoteConfig>) {
        response = Mutex(initial)
    }

    func set(_ outcome: APIOutcome<Components.Schemas.RemoteConfig>) {
        response.withLock { $0 = outcome }
    }

    func fetch() -> APIOutcome<Components.Schemas.RemoteConfig> {
        count.withLock { $0 += 1 }
        return response.withLock { $0 }
    }

    var value: Int {
        count.withLock { $0 }
    }
}

private func makeTempCacheURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("kg-remote-config-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("remote-config.json", isDirectory: false)
}

private nonisolated func makeRemoteSchema(
    minVersion: String = "1.0.0",
    ttlSeconds: Int = 3600,
    puzzleEnabled: Bool = true
) -> Components.Schemas.RemoteConfig {
    .init(
        minimumSupportedVersion: minVersion,
        ttlSeconds: ttlSeconds,
        features: .init(contentPacks: true, parentInsights: false),
        games: .init(additionalProperties: ["puzzle": .init(enabled: puzzleEnabled)])
    )
}

struct RemoteConfigTests {
    @Test func semVerComparisonHandlesOrderingAndInvalidStrings() {
        #expect(SemVer.isVersion("1.0.0", below: "1.2.0"))
        #expect(SemVer.isVersion("1.2.0", below: "1.10.0"))
        #expect(!SemVer.isVersion("1.2.0", below: "1.2.0"))
        #expect(!SemVer.isVersion("2.0.0", below: "1.9.9"))
        #expect(!SemVer.isVersion("bad", below: "1.2.0"))
        #expect(!SemVer.isVersion("1.0.0", below: "invalid"))
    }

    @Test @MainActor func snapshotFiltersDisabledGamesAndChecksUpdateNotice() {
        let disabled = RemoteConfigData(
            minimumSupportedVersion: "1.5.0",
            ttlSeconds: 3600,
            features: .init(contentPacks: true, parentInsights: false),
            disabledGames: [GameID.puzzle.rawValue]
        )
        let snapshot = RemoteConfigSnapshot(config: disabled, appVersion: "1.2.0")

        #expect(snapshot.needsUpdateNotice)
        #expect(!snapshot.isGameEnabled(.puzzle))
        #expect(snapshot.isGameEnabled(.runner))
        let visible = snapshot.visibleGames(from: GameCatalog.all)
        #expect(!visible.contains { $0.id == .puzzle })
        #expect(visible.count == GameCatalog.all.count - 1)
    }

    @Test func cacheHonoursTTLAndExpiresAfterThirtyDaysOffline() async {
        let cacheURL = makeTempCacheURL()
        defer { try? FileManager.default.removeItem(at: cacheURL.deletingLastPathComponent()) }

        let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let counter = FetchCounter(.ok(makeRemoteSchema(minVersion: "1.3.0", ttlSeconds: 3600, puzzleEnabled: false)))

        let store = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: "1.0.0",
            now: { clock.now() },
            fetcher: { _ in counter.fetch() }
        )

        let first = await store.refresh()
        #expect(counter.value == 1)
        #expect(!first.isGameEnabled(GameID.puzzle.rawValue))

        // Inside TTL: should skip network.
        clock.advance(by: 1800)
        _ = await store.refresh()
        #expect(counter.value == 1)

        // Past TTL while offline: should fetch once and keep cached value.
        clock.advance(by: 3600)
        counter.set(.unavailable(.offline))
        let offline = await store.refresh()
        #expect(counter.value == 2)
        #expect(!offline.isGameEnabled(GameID.puzzle.rawValue))

        // Past 30-day offline max age: falls back to bundled defaults.
        clock.advance(by: RemoteConfigStore.maxOfflineAgeSeconds + 60)
        let expired = await store.refresh()
        #expect(expired == DefaultRemoteConfig.bundled)
    }

    @Test func ttlIsClampedToMaxOfflineAge() {
        let huge = makeRemoteSchema(ttlSeconds: Int.max)
        let parsed = RemoteConfigData(from: huge)
        #expect(parsed.ttlSeconds == Int(RemoteConfigStore.maxOfflineAgeSeconds))

        let tiny = makeRemoteSchema(ttlSeconds: 1)
        #expect(RemoteConfigData(from: tiny).ttlSeconds == 60)
    }

    @Test func corruptCacheIsIgnoredSilently() async {
        let cacheURL = makeTempCacheURL()
        let directory = cacheURL.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: directory) }

        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? Data("{not valid json".utf8).write(to: cacheURL)

        let store = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: "1.0.0",
            fetcher: { _ in .unavailable(.notConfigured) }
        )
        let config = await store.currentConfig()
        #expect(config == DefaultRemoteConfig.bundled)
    }

    @Test func sinkConcurrentHandlesBackgroundPublisherWithoutIsolationCrash() async {
        let subject = PassthroughSubject<Int, Never>()
        let received = Mutex<Int?>(nil)
        let resumed = Mutex(false)
        var cancellable: AnyCancellable?

        await withCheckedContinuation { continuation in
            cancellable = subject
                .receive(on: DispatchQueue.global(qos: .userInitiated))
                .sinkConcurrent { value in
                    received.withLock { $0 = value }
                    let shouldResume = resumed.withLock { already in
                        if already { return false }
                        already = true
                        return true
                    }
                    if shouldResume { continuation.resume() }
                }
            subject.send(42)
        }

        cancellable?.cancel()
        #expect(received.withLock { $0 } == 42)
    }

    @Test func reloadPersistsValidCacheAndIgnoresExpiredOnDisk() async {
        let cacheURL = makeTempCacheURL()
        defer { try? FileManager.default.removeItem(at: cacheURL.deletingLastPathComponent()) }

        let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let writer = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: "1.0.0",
            now: { clock.now() },
            fetcher: { _ in .ok(makeRemoteSchema(minVersion: "1.4.0", ttlSeconds: 3600, puzzleEnabled: false)) }
        )
        _ = await writer.refresh()

        let reader = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: "1.0.0",
            now: { clock.now() },
            fetcher: { _ in .unavailable(.offline) }
        )
        #expect(await reader.currentConfig().minimumSupportedVersion == "1.4.0")

        clock.advance(by: RemoteConfigStore.maxOfflineAgeSeconds + 60)
        let expiredReader = RemoteConfigStore(
            cacheURL: cacheURL,
            appVersion: "1.0.0",
            now: { clock.now() },
            fetcher: { _ in .unavailable(.offline) }
        )
        #expect(await expiredReader.currentConfig() == DefaultRemoteConfig.bundled)
    }

    @Test @MainActor func serviceLifecycleLoadsCacheObservesAndCancels() async {
        let cacheURL = makeTempCacheURL()
        defer { try? FileManager.default.removeItem(at: cacheURL.deletingLastPathComponent()) }

        let service = RemoteConfigService(api: APIService(environment: nil), cacheURL: cacheURL, appVersion: "1.0.0")
        await service.loadCached()
        #expect(service.snapshot.config == DefaultRemoteConfig.bundled)

        service.startObservingForeground()
        service.scheduleRefresh()
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await Task.yield()
        service.stopObservingForeground()
    }

    @Test func refreshIfCurrentReturnsNilWhenCancelled() async {
        let store = RemoteConfigStore(
            cacheURL: nil,
            appVersion: "1.0.0",
            fetcher: { _ in
                try? await Task.sleep(for: .milliseconds(50))
                return .ok(makeRemoteSchema(minVersion: "9.9.9"))
            }
        )
        let task = Task { await store.refreshIfCurrent(force: true) }
        task.cancel()
        let result = await task.value
        #expect(result == nil)
        #expect(await store.currentConfig() == DefaultRemoteConfig.bundled)
    }
}
