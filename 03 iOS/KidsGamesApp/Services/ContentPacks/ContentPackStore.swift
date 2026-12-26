//
//  ContentPackStore.swift
//  KidsGamesApp
//
//  Actor owning content-pack catalog caching, signed-manifest downloads,
//  CryptoKit SHA-256 verification, atomic staging/install, and backup exclusion (KG-121).
//  Contract: .okf/api/ios-integration.md#content-packs-flow.
//

import CryptoKit
import Foundation
import KidsGamesAPIClient

actor ContentPackStore {
    typealias AssetDownloader = @Sendable (URL) async throws -> Data
    typealias CatalogFetcher = @Sendable () async -> APIOutcome<Components.Schemas.PackListResponse>
    typealias ManifestFetcher = @Sendable (String, Int, String?) async -> APIOutcome<Components.Schemas.PackManifest>

    private static let packIDRegex = try? NSRegularExpression(pattern: #"^[a-z0-9]+(?:-[a-z0-9]+)*$"#)
    private static let assetIDRegex = try? NSRegularExpression(pattern: #"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$"#)

    private let rootDirectory: URL
    private let catalogCacheURL: URL
    private let fetchCatalog: CatalogFetcher
    private let fetchManifest: ManifestFetcher
    private let downloadAsset: AssetDownloader

    init(
        rootDirectory: URL? = nil,
        fetchCatalog: @escaping CatalogFetcher,
        fetchManifest: @escaping ManifestFetcher,
        downloadAsset: @escaping AssetDownloader = ContentPackStore.defaultDownloadAsset
    ) {
        let base = rootDirectory ?? Self.defaultRootDirectory()
        self.rootDirectory = base
        self.catalogCacheURL = base.appendingPathComponent("catalog.json", isDirectory: false)
        self.fetchCatalog = fetchCatalog
        self.fetchManifest = fetchManifest
        self.downloadAsset = downloadAsset
    }

    func loadCachedCatalog() -> [ContentPackSummary] {
        guard let data = try? Data(contentsOf: catalogCacheURL) else {
            return [.starter]
        }
        let decoder = JSONDecoder()
        guard let entries = try? decoder.decode([ContentPackSummary].self, from: data) else {
            return [.starter]
        }
        return Self.mergeCatalog(remote: entries)
    }

    func refreshCatalog(remoteEnabled: Bool) async -> [ContentPackSummary] {
        guard remoteEnabled else {
            return loadCachedCatalog()
        }
        let outcome = await fetchCatalog()
        guard case let .ok(response) = outcome else {
            return loadCachedCatalog()
        }
        let remoteSummaries = response.packs.map(ContentPackSummary.init(from:))
        let merged = Self.mergeCatalog(remote: remoteSummaries)
        saveCatalog(remoteSummaries)
        return merged
    }

    /// Downloads every asset for `pack`, verifies SHA-256 digests in a temporary directory,
    /// sets `isExcludedFromBackup`, and atomically moves the completed directory into place.
    /// Any failure leaves nothing newly installed.
    func install(pack: ContentPackSummary, entitlementToken: String?) async -> Result<InstalledPackPayload, ContentPackInstallError> {
        guard Self.isValidPackID(pack.id) else { return .failure(.invalidPackID) }
        guard pack.version >= 1 else { return .failure(.downloadFailed) }

        let manifest: Components.Schemas.PackManifest
        switch await resolveManifest(for: pack, entitlementToken: entitlementToken) {
        case let .success(value):
            manifest = value
        case let .failure(error):
            return .failure(error)
        }

        let tmpParent = rootDirectory.appendingPathComponent(".tmp", isDirectory: true)
        let stagingDir: URL
        switch prepareStagingDirectory(in: tmpParent) {
        case let .success(url):
            stagingDir = url
        case let .failure(error):
            return .failure(error)
        }
        defer { cleanupDirectoryIfPresent(stagingDir) }

        let stagedAssets: ([InstalledPackAssetRecord], Int)
        switch await stageAssets(manifest.assets, in: stagingDir) {
        case let .success(result):
            stagedAssets = result
        case let .failure(error):
            return .failure(error)
        }

        switch commitStagingDirectory(stagingDir, packID: pack.id, version: pack.version, tmpParent: tmpParent) {
        case let .success(destination):
            return .success(InstalledPackPayload(
                packID: pack.id, gameID: pack.game, version: pack.version, tier: pack.tier,
                sizeBytes: stagedAssets.1, title: pack.title, assets: stagedAssets.0,
                installedDirectory: destination
            ))
        case let .failure(error):
            return .failure(error)
        }
    }

    private func resolveManifest(
        for pack: ContentPackSummary,
        entitlementToken: String?
    ) async -> Result<Components.Schemas.PackManifest, ContentPackInstallError> {
        switch await fetchManifest(pack.id, pack.version, entitlementToken) {
        case let .ok(value):
            .success(value)
        case .unavailable(.unauthorized):
            .failure(.entitlementRequired)
        case let .unavailable(reason):
            .failure(.apiUnavailable(reason))
        }
    }

    private func prepareStagingDirectory(in tmpParent: URL) -> Result<URL, ContentPackInstallError> {
        let stagingDir = tmpParent.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try ensureDirectoryExcludedFromBackup(rootDirectory)
            try ensureDirectoryExcludedFromBackup(tmpParent)
            try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            setExcludedFromBackup(stagingDir)
            return .success(stagingDir)
        } catch {
            return .failure(.fileSystemError)
        }
    }

    private func cleanupDirectoryIfPresent(_ url: URL) {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    private func stageAssets(
        _ assets: [Components.Schemas.PackAsset],
        in stagingDir: URL
    ) async -> Result<([InstalledPackAssetRecord], Int), ContentPackInstallError> {
        var installedAssets: [InstalledPackAssetRecord] = []
        var totalBytes = 0

        for asset in assets {
            switch await stageSingleAsset(asset, in: stagingDir) {
            case let .success(record):
                totalBytes += record.sizeBytes
                installedAssets.append(record)
            case let .failure(error):
                return .failure(error)
            }
        }
        return .success((installedAssets, totalBytes))
    }

    private func stageSingleAsset(
        _ asset: Components.Schemas.PackAsset,
        in stagingDir: URL
    ) async -> Result<InstalledPackAssetRecord, ContentPackInstallError> {
        guard Self.isValidAssetID(asset.id) else {
            return .failure(.invalidAssetID)
        }
        guard let url = Self.validatedDownloadURL(asset.url) else {
            return .failure(.invalidAssetURL)
        }

        let bytes: Data
        do {
            try Task.checkCancellation()
            bytes = try await downloadAsset(url)
            try Task.checkCancellation()
        } catch {
            return .failure(.downloadFailed)
        }

        let digest = Self.sha256Hex(of: bytes)
        guard digest == asset.sha256.lowercased() else {
            return .failure(.hashMismatch(assetID: asset.id))
        }

        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension.lowercased()
        let fileName = "\(asset.id).\(ext)"
        let fileURL = stagingDir.appendingPathComponent(fileName, isDirectory: false)
        do {
            try bytes.write(to: fileURL, options: [.atomic])
            setExcludedFromBackup(fileURL)
        } catch {
            return .failure(.fileSystemError)
        }

        return .success(
            InstalledPackAssetRecord(
                id: asset.id,
                fileName: fileName,
                sha256: digest,
                sizeBytes: bytes.count,
                accessibilityLabel: asset.accessibilityLabel.additionalProperties
            )
        )
    }

    private func commitStagingDirectory(
        _ stagingDir: URL,
        packID: String,
        version: Int,
        tmpParent: URL
    ) -> Result<URL, ContentPackInstallError> {
        let fileManager = FileManager.default
        let packParent = rootDirectory.appendingPathComponent(packID, isDirectory: true)
        let destination = packParent.appendingPathComponent("\(version)", isDirectory: true)
        let backupURL = tmpParent.appendingPathComponent("backup-\(UUID().uuidString)", isDirectory: true)

        do {
            try ensureDirectoryExcludedFromBackup(packParent)
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.moveItem(at: destination, to: backupURL)
            }
            return swapIntoDestination(stagingDir, destination: destination, backupURL: backupURL)
        } catch {
            return .failure(.fileSystemError)
        }
    }

    private func swapIntoDestination(
        _ stagingDir: URL,
        destination: URL,
        backupURL: URL
    ) -> Result<URL, ContentPackInstallError> {
        let fileManager = FileManager.default
        do {
            try fileManager.moveItem(at: stagingDir, to: destination)
            setExcludedFromBackup(destination)
            if fileManager.fileExists(atPath: backupURL.path) {
                try? fileManager.removeItem(at: backupURL)
            }
            return .success(destination)
        } catch {
            if fileManager.fileExists(atPath: backupURL.path) {
                try? fileManager.moveItem(at: backupURL, to: destination)
            }
            return .failure(.fileSystemError)
        }
    }

    func versionDirectory(packID: String, version: Int) -> URL {
        rootDirectory
            .appendingPathComponent(packID, isDirectory: true)
            .appendingPathComponent("\(version)", isDirectory: true)
    }

    private func saveCatalog(_ entries: [ContentPackSummary]) {
        do {
            try ensureDirectoryExcludedFromBackup(rootDirectory)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: catalogCacheURL, options: [.atomic])
            setExcludedFromBackup(catalogCacheURL)
        } catch {
            // Offline-first: cache write errors never block gameplay or parent settings.
        }
    }

    private func ensureDirectoryExcludedFromBackup(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        setExcludedFromBackup(url)
    }

    private func setExcludedFromBackup(_ url: URL) {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(values)
    }
}

extension ContentPackStore {
    nonisolated static func defaultAssetDirectory(packID: String, version: Int, rootDirectory: URL? = nil) -> URL {
        let base = rootDirectory ?? defaultRootDirectory()
        return base
            .appendingPathComponent(packID, isDirectory: true)
            .appendingPathComponent("\(version)", isDirectory: true)
    }

    nonisolated static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func mergeCatalog(remote: [ContentPackSummary]) -> [ContentPackSummary] {
        var result: [ContentPackSummary] = [.starter]
        var seen: Set<String> = [ContentPackSummary.starterID]
        for entry in remote where !seen.contains(entry.id) {
            seen.insert(entry.id)
            result.append(entry)
        }
        return result
    }

    nonisolated static func isValidPackID(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 64, let regex = packIDRegex else { return false }
        let range = NSRange(value.startIndex..., in: value)
        return regex.firstMatch(in: value, range: range) != nil
    }

    nonisolated static func isValidAssetID(_ value: String) -> Bool {
        guard !value.isEmpty, !value.contains(".."), let regex = assetIDRegex else { return false }
        let range = NSRange(value.startIndex..., in: value)
        return regex.firstMatch(in: value, range: range) != nil
    }

    nonisolated static func validatedDownloadURL(_ raw: String) -> URL? {
        guard let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return nil
        }
        let isLocal = host == "127.0.0.1" || host == "localhost" || host == "::1"
        guard scheme == "https" || (scheme == "http" && isLocal) else {
            return nil
        }
        return components.url
    }

    nonisolated static func defaultRootDirectory() -> URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ContentPacks", isDirectory: true)
    }

    nonisolated static func defaultDownloadAsset(_ url: URL) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
            throw ContentPackInstallError.downloadFailed
        }
        return data
    }
}
