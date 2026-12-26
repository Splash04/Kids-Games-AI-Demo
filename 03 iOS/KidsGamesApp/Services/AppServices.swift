//
//  AppServices.swift
//  KidsGamesApp
//
//  Composition root for the service layer described in .okf/architecture/service-contracts.md.
//  Injected into the view hierarchy via `.environment(services)` and read
//  with `@Environment(AppServices.self)`.
//

import Foundation
import Observation
import SwiftData

@Observable
final class AppServices {
    let userService: DefaultUserService
    let progress: DefaultGameProgressService
    let analytics: DefaultAnalyticsService
    let localization: DefaultLocalizationService
    let subscription: DefaultSubscriptionService
    let timeLimits: DefaultTimeLimitService
    let companionMemory: CompanionMemoryService
    let wordProgress: WordProgressService
    let cloudKit: LocalOnlyCloudKitService
    let api: APIService
    let remoteConfig: RemoteConfigService
    let contentPacks: ContentPackService
    let parentInsights: ParentInsightsService
    let feedback: FeedbackService
    let sensoryFeedback: SensoryFeedbackService
    let haptics: HapticService
    let voice: VoiceService
    let music: MusicService
    let microphone: MicrophoneService
    let companionName: CompanionNameService
    let homeSettings: HomeSettingsService
    let microphoneSettings: MicrophoneSettingsService
    /// True once `bootstrap()` has finished, whether or not it succeeded: the launch gate waits for it.
    private(set) var isRestored = false

    /// `makeListeningAnalyzer` comes from the App hub (`SpeechSignal`): Services sit below the speech
    /// module. The microphone gate stays closed until KG-070, so nothing listens either way.
    init(
        modelContext: ModelContext,
        api: APIService = APIService(),
        makeListeningAnalyzer: @escaping @MainActor () -> any ListeningAnalyzer = { SilentListeningAnalyzer() }
    ) {
        let user = DefaultUserService(modelContext: modelContext)
        userService = user
        progress = DefaultGameProgressService(modelContext: modelContext, userService: user)
        analytics = DefaultAnalyticsService(modelContext: modelContext, userService: user)
        localization = DefaultLocalizationService(userService: user)
        subscription = DefaultSubscriptionService(userService: user, container: modelContext.container, store: AppStoreClient())
        timeLimits = DefaultTimeLimitService(modelContext: modelContext, userService: user)
        companionMemory = CompanionMemoryService(modelContext: modelContext, userService: user)
        wordProgress = WordProgressService(modelContext: modelContext, userService: user)
        companionName = CompanionNameService(userService: user)
        homeSettings = HomeSettingsService(userService: user)
        microphoneSettings = MicrophoneSettingsService(userService: user, permission: SystemMicrophonePermission())
        cloudKit = LocalOnlyCloudKitService()
        self.api = api
        let remoteConfigService = RemoteConfigService(api: api)
        remoteConfig = remoteConfigService
        contentPacks = ContentPackService(
            container: modelContext.container,
            api: api,
            remoteConfig: remoteConfigService,
            progress: progress,
            subscription: subscription
        )
        parentInsights = ParentInsightsService(
            container: modelContext.container,
            userService: user,
            timeLimits: timeLimits,
            progress: progress,
            remoteConfig: remoteConfigService,
            api: api
        )
        feedback = FeedbackService(modelContext: modelContext, userService: user, api: api)
        sensoryFeedback = SensoryFeedbackService(userService: user)
        haptics = HapticService(sensoryFeedback: sensoryFeedback)
        voice = VoiceService(sensoryFeedback: sensoryFeedback, audio: SystemVoiceAudio())
        music = MusicService(sensoryFeedback: sensoryFeedback, voice: voice)
        // Opens only when the parent turned the microphone on and iOS allows it (KG-070).
        microphone = MicrophoneService(
            access: ParentMicrophoneAccess(settings: microphoneSettings),
            input: SystemMicrophoneInput(),
            echoPlayer: SystemEchoPlayer(),
            makeAnalyzer: makeListeningAnalyzer,
            isAppSounding: { [voice, music] in voice.isSpeaking || music.isBedPlaying }
        )
    }

    /// Names the dog «Бим» for a UI-testing launch that asked for it, unless a name is already chosen.
    func applyUITestingNamePreset(_ enabled: Bool) {
        guard enabled, !companionName.isChosen else { return }
        companionName.choose("Бим")
    }

    /// One-time startup work: restore (or create) the user, apply the saved
    /// language, derive paid access from the App Store and follow its updates (KG-012).
    func bootstrap() async {
        defer { isRestored = true }
        do {
            try await userService.createOrRestoreUser()
            // Before anything else can fail: UI tests must not stop at the name picker.
            applyUITestingNamePreset(UITestingLaunch.current.presetCompanionName)
            localization.loadSavedLanguage()
            microphoneSettings.reconcile()
            subscription.startListening()
            await subscription.refresh()
            await remoteConfig.loadCached()
            remoteConfig.startObservingForeground()
            // Never wait on the network during launch (KG-065, KG-120).
            remoteConfig.scheduleRefresh()
            await contentPacks.loadCached()
            contentPacks.scheduleRefresh()
            parentInsights.syncFromUser()
            parentInsights.scheduleRefreshIfEnabled()
            feedback.reloadItems()
            feedback.scheduleFlush()
            // A calm moment: the launch backdrop is still up, so the voice's first-use load happens here
            // instead of freezing the yard when the dog greets (KG-065).
            await voice.warmUp()
        } catch {
            // Offline-first rule: never block the UI on startup errors.
            analytics.logEvent(type: "error", gameID: nil, metadata: ["phase": "bootstrap"])
        }
    }
}
