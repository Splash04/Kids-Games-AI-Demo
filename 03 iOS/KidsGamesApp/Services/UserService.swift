//
//  UserService.swift
//  KidsGamesApp
//
//  User identity & profile — see .okf/architecture/service-contracts.md.
//  Creates the account on first launch, on the free tier (paid access is the App
//  Store's, KG-012), and restores it on subsequent launches.
//

import Foundation
import Observation
import SwiftData

protocol UserService {
    var currentUser: User? { get }
    func createOrRestoreUser() async throws
    func syncUserProfile() async throws
    func getSubscriptionStatus() async -> SubscriptionStatus
}

@Observable
final class DefaultUserService: UserService {
    private let modelContext: ModelContext
    private(set) var currentUser: User?

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func createOrRestoreUser() async throws {
        if let existing = try modelContext.fetch(FetchDescriptor<User>()).first {
            currentUser = existing
            return
        }
        // First launch: the free tier. Paid access comes only from a verified App Store subscription;
        // Apple's introductory offer is the only trial (KG-012, PD-03).
        let user = User(
            parentName: "",
            subscriptionStatus: .free,
            languageCode: AppLanguage.deviceDefault.rawValue
        )
        modelContext.insert(user)
        try modelContext.save()
        currentUser = user
    }

    func syncUserProfile() async throws {
        // TODO(KG-014): CloudKit sync — requires the CloudKit capability + a signing
        // team; see LocalOnlyCloudKitService and .okf/workflow/local-development.md.
        currentUser?.lastSyncDate = .now
        try save()
    }

    func getSubscriptionStatus() async -> SubscriptionStatus {
        currentUser?.subscriptionStatus ?? .free
    }

    func save() throws {
        try modelContext.save()
    }
}
