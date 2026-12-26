//
//  CloudKitService.swift
//  KidsGamesApp
//
//  iCloud sync — see .okf/architecture/service-contracts.md.
//
//  The CloudKit capability requires a Development Team + container configured
//  in Signing & Capabilities (.okf/workflow/local-development.md). Until then the app runs with
//  this local-only implementation so games stay 100% offline-capable; records
//  keep `syncedToCloud == false` and will be drained once real sync lands.
//

import Foundation
import Observation

protocol CloudKitService {
    var isAvailable: Bool { get }
    /// Pushes pending local changes to iCloud when online.
    func syncPendingChanges() async throws
}

@Observable
final class LocalOnlyCloudKitService: CloudKitService {
    let isAvailable = false

    func syncPendingChanges() async throws {
        // TODO(KG-015): Implement with CKSyncEngine against the private database
        // (parental-control data must never go to the public database —
        // see .okf/architecture/service-contracts.md.
    }
}
