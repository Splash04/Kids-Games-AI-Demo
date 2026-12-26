//
//  PreviewSupport.swift
//  KidsGamesApp
//
//  Mocked data for SwiftUI previews (project rule: every view previews with
//  mocked data, no network). Builds an in-memory SwiftData stack.
//

import Foundation
import SwiftData

enum PreviewSupport {
    /// AppServices backed by an in-memory ModelContainer with a trial user.
    static func services() -> AppServices {
        let container: ModelContainer
        do {
            container = try KidsGamesStore.makeContainer(inMemoryName: "preview")
        } catch {
            // Preview-only in-memory store; a failure here indicates a schema
            // mismatch that should surface loudly during development rather
            // than silently crash via force-try.
            fatalError("PreviewSupport failed to build in-memory ModelContainer: \(error)")
        }
        let context = container.mainContext
        let user = User(parentName: "Preview", subscriptionStatus: .trial, languageCode: "en")
        user.trialEndDate = Calendar.current.date(byAdding: .month, value: 1, to: .now)
        context.insert(user)
        try? context.save()
        let services = AppServices(modelContext: context)
        // Bootstrap asynchronously; previews render before this completes, so
        // any preview relying on bootstrapped state should await it separately.
        Task { await services.bootstrap() }
        return services
    }
}
