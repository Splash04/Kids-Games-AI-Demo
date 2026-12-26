//
//  PaymentSimulation.swift
//  KidsGamesApp
//
//  DEBUG builds only (KG-096): lets a developer simulate the subscription on a device from parent
//  controls — follow the real state, force it on, or force it off. The whole file is compiled only
//  under `#if DEBUG`, so release, TestFlight and App Store builds contain no way to change entitlement;
//  `PaymentSimulationTests.theSimulationIsOnlyEverCompiledForDebug` fails if any app file mentions it
//  outside an `#if DEBUG` block. Contract: .okf/features/subscription.md.
//

#if DEBUG
import Foundation

enum PaymentSimulation: String, CaseIterable, Sendable {
    /// Follow the real subscription state.
    case real
    /// Every game unlocked.
    case subscribed
    /// Paid games locked, even during a trial.
    case free

    /// The access this mode forces; nil follows the real state.
    var forcedAccess: Bool? {
        switch self {
        case .real: nil
        case .subscribed: true
        case .free: false
        }
    }
}

/// Keeps the developer's choice across launches in the Keychain, beside the PIN (no required-reason API).
struct PaymentSimulationStore {
    static let defaultKey = "debug-payment-simulation"

    let key: String
    private let lookup: @MainActor (String) -> KeychainLookup
    private let write: @MainActor (Data, String) -> Bool

    /// `lookup` and `write` reach the Keychain; tests replace them or pass their own key.
    init(
        key: String = PaymentSimulationStore.defaultKey,
        lookup: @escaping @MainActor (String) -> KeychainLookup = { KeychainHelper.lookup(key: $0) },
        write: @escaping @MainActor (Data, String) -> Bool = { KeychainHelper.save($0, key: $1) }
    ) {
        self.key = key
        self.lookup = lookup
        self.write = write
    }

    /// The saved mode; `.real` when nothing (or nothing readable) is saved, and for the default key
    /// under unit tests, so a choice saved on the simulator never leaks into other suites.
    func load() -> PaymentSimulation {
        if key == Self.defaultKey, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return .real
        }
        guard case let .found(data) = lookup(key),
              let raw = String(data: data, encoding: .utf8) else { return .real }
        return PaymentSimulation(rawValue: raw) ?? .real
    }

    /// `.real` forgets the choice; any other mode is saved.
    func save(_ mode: PaymentSimulation) {
        guard mode != .real else {
            KeychainHelper.delete(key: key)
            return
        }
        _ = write(Data(mode.rawValue.utf8), key)
    }
}
#endif
