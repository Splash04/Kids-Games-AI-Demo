//
//  KidsGamesSchema.swift
//  KidsGamesApp
//
//  Versioned SwiftData schema, migration plan, and the single container factory —
//  see .okf/architecture/data-schema.md.
//

import Foundation
import SwiftData

/// The first shipped schema. Never edit a shipped schema version: copy it into the next one
/// (see "Versioning" in `.okf/architecture/data-schema.md`). Its models are frozen in `SchemaV1.swift`.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self
        ]
    }
}

/// `User` gained the voice, music and setup-completed sensory fields (KG-025). Its models are
/// frozen in `SchemaV2.swift`.
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self
        ]
    }
}

/// Adds `CompanionState`, the companion's persisted needs, memory, bandit and decision log (KG-081).
/// Its models are frozen in `SchemaV3.swift`.
enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self
        ]
    }
}

/// `User` gained the companion name and its chosen flag (KG-089). Its models are frozen in
/// `SchemaV4.swift`.
enum SchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self
        ]
    }
}

/// Adds `WordProgress`, the speech engine's per-word ladders (KG-050). Its models are frozen in
/// `SchemaV5.swift`.
enum SchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self
        ]
    }
}

/// `User` gains `yardHomeEnabled`, the parent's choice to open on the games instead of the yard
/// (KG-095). Its models are frozen in `SchemaV6.swift`.
enum SchemaV6: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self
        ]
    }
}

/// `User` gains `microphoneEnabled`, the parent's microphone setting, off by default (KG-070).
/// Its models are frozen in `SchemaV7.swift`.
enum SchemaV7: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(7, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self
        ]
    }
}

/// Adds `InstalledContentPack` for verified downloaded Find a Pair packs (KG-121).
/// Its models are frozen in `SchemaV8.swift`.
enum SchemaV8: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(8, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self,
            InstalledContentPack.self
        ]
    }
}

/// Adds `User.parentInsightsEnabled` (default false) and `InsightQueueItem` (KG-122).
/// Its models are frozen in `SchemaV9.swift`.
enum SchemaV9: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(9, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self,
            InstalledContentPack.self,
            InsightQueueItem.self
        ]
    }
}

/// The current schema: adds `ParentFeedback.consentGranted` (default false) for
/// consent-gated feedback delivery (KG-134).
/// The models are declared in `extension SchemaV10` in their own files and exposed to the app
/// through top-level typealiases.
enum SchemaV10: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(10, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            User.self,
            GameProgress.self,
            TimeLimitSettings.self,
            DailyUsage.self,
            AnalyticsEvent.self,
            ParentFeedback.self,
            SubscriptionInfo.self,
            CompanionState.self,
            WordProgress.self,
            InstalledContentPack.self,
            InsightQueueItem.self
        ]
    }
}

enum KidsGamesMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self,
                                                      SchemaV6.self, SchemaV7.self, SchemaV8.self, SchemaV9.self, SchemaV10.self] }
    /// V1 → V2, V3 → V4, V5 → V6, V6 → V7 and V9 → V10 only add fields with declared defaults;
    /// V2 → V3, V4 → V5 and V7 → V8 add models; V8 → V9 adds `User.parentInsightsEnabled` and
    /// `InsightQueueItem`, every field with a declared default, so all are lightweight.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
            .lightweight(fromVersion: SchemaV7.self, toVersion: SchemaV8.self),
            .lightweight(fromVersion: SchemaV8.self, toVersion: SchemaV9.self),
            .lightweight(fromVersion: SchemaV9.self, toVersion: SchemaV10.self)
        ]
    }
}

enum KidsGamesStore {
    /// The current schema; the only list of models in the app.
    static var schema: Schema { Schema(versionedSchema: SchemaV10.self) }

    /// The one way to build a container. `inMemoryName` gives tests and previews an isolated
    /// in-memory store; `url` opens a file store (tests); neither opens the app's default store.
    static func makeContainer(inMemoryName: String? = nil, url: URL? = nil) throws -> ModelContainer {
        let configuration: ModelConfiguration
        if let inMemoryName {
            configuration = ModelConfiguration(inMemoryName, schema: schema, isStoredInMemoryOnly: true)
        } else if let url {
            configuration = ModelConfiguration(schema: schema, url: url)
        } else {
            configuration = ModelConfiguration(schema: schema)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: KidsGamesMigrationPlan.self,
            configurations: configuration
        )
    }
}
