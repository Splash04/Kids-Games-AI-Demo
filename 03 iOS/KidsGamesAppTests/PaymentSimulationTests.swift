//
//  PaymentSimulationTests.swift
//  KidsGamesAppTests
//
//  The DEBUG-only payment simulation (KG-096): each mode decides access, the choice is saved and
//  `.real` forgets it, the service saves what it is set to, and — the release guarantee — no app file
//  mentions the simulation outside an `#if DEBUG` block.
//

import Foundation
@testable import KidsGamesApp
import SwiftData
import Testing

@MainActor
struct PaymentSimulationTests {
    // Retained for the tests' lifetime: a deallocated container resets its contexts.
    private let container: ModelContainer
    private let userService: DefaultUserService
    private let key = "PaymentSimulationTests.\(UUID().uuidString)"

    init() async throws {
        container = try KidsGamesStore.makeContainer(inMemoryName: UUID().uuidString)
        userService = DefaultUserService(modelContext: container.mainContext)
        try await userService.createOrRestoreUser()
    }

    private func makeService(store: FakeStoreClient = FakeStoreClient()) -> DefaultSubscriptionService {
        DefaultSubscriptionService(
            userService: userService, container: container, store: store,
            now: { FakeStoreClient.start.addingTimeInterval(86_400) }, simulationStore: PaymentSimulationStore(key: key))
    }

    private func service(_ mode: PaymentSimulation, store: FakeStoreClient = FakeStoreClient()) -> DefaultSubscriptionService {
        let service = makeService(store: store)
        service.simulation = mode
        return service
    }

    @Test func eachModeDecidesAccess() async {
        defer { PaymentSimulationStore(key: key).save(.real) }
        #expect(service(.free).canAccessGame(.puzzle), "a free game stays open")
        #expect(!service(.real).canAccessGame(.runner), "real follows the store: nothing bought")
        #expect(service(.real).canAccessGame(.puzzle))
        #expect(service(.subscribed).canAccessGame(.runner))
        #expect(service(.subscribed).isSubscriptionActive)
        let paid = FakeStoreClient()
        paid.entitlements = [FakeStoreClient.monthly()]
        let subscribed = service(.free, store: paid)
        await subscribed.refresh()
        #expect(!subscribed.canAccessGame(.runner), "free locks a paid game even with a real subscription")
        subscribed.simulation = .real
        #expect(subscribed.canAccessGame(.runner))
    }

    @Test func theChoiceIsSavedAndRealForgetsIt() {
        let store = PaymentSimulationStore(key: key)
        defer { store.save(.real) }
        #expect(store.load() == .real)
        store.save(.subscribed)
        #expect(PaymentSimulationStore(key: key).load() == .subscribed)
        store.save(.real)
        #expect(KeychainHelper.lookup(key: key) == .missing, ".real leaves nothing saved")
        let damaged = PaymentSimulationStore(key: key) { _ in .found(Data("garbage".utf8)) }
        #expect(damaged.load() == .real)
        let failing = PaymentSimulationStore(key: key) { _ in .failed(errSecInteractionNotAllowed) }
        #expect(failing.load() == .real)
    }

    @Test func settingTheServicePropertySavesIt() {
        defer { PaymentSimulationStore(key: key).save(.real) }
        _ = service(.free)
        let reopened = makeService()
        #expect(reopened.simulation == .free)
    }

    @Test func theDefaultStoreIgnoresASavedChoiceUnderUnitTests() {
        #expect(PaymentSimulationStore().load() == .real)
    }

    /// The release guarantee: every mention of the simulation in app code sits inside `#if DEBUG`.
    @Test func theSimulationIsOnlyEverCompiledForDebug() throws {
        let appRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../KidsGamesApp")
            .standardized
        let files = try #require(FileManager.default.enumerator(at: appRoot, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        #expect(files.count > 50, "the app sources were found")
        var violations: [String] = []
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            violations += Self.releaseMentions(in: lines).map { "\(file.lastPathComponent):\($0)" }
        }
        #expect(violations.isEmpty, "mentioned outside #if DEBUG: \(violations)")
    }

    /// 1-based line numbers that mention the simulation while not inside an `#if DEBUG` branch. Each
    /// `#if` pushes whether its branch is DEBUG; `#else`/`#elseif` flips a DEBUG branch to release.
    /// Comment lines are not compiled, so they never count.
    nonisolated static func releaseMentions(in lines: [String]) -> [Int] {
        var branches: [Bool] = []
        var found: [Int] = []
        for (index, raw) in lines.enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if") {
                branches.append(line == "#if DEBUG")
            } else if line.hasPrefix("#else") || line.hasPrefix("#elseif"), !branches.isEmpty {
                branches[branches.count - 1] = false
            } else if line.hasPrefix("#endif"), !branches.isEmpty {
                branches.removeLast()
            } else if !line.hasPrefix("//"), Self.mentionsSimulation(line), !branches.contains(true) {
                found.append(index + 1)
            }
        }
        return found
    }

    private nonisolated static func mentionsSimulation(_ line: String) -> Bool {
        line.contains("PaymentSimulation") || line.contains("simulation") || line.contains("Simulation")
    }

    @Test func theGuardSeesAnElseBranchAsRelease() {
        let lines = [
            "#if DEBUG", "let a = PaymentSimulation.real", "#else", "let b = PaymentSimulation.real", "#endif",
            "let c = simulation", "// PaymentSimulation in a comment"
        ]
        #expect(Self.releaseMentions(in: lines) == [4, 6])
    }
}
