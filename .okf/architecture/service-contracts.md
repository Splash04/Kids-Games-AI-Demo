---
type: Architecture
title: Service contracts
description: Responsibilities and boundaries for user, progress, analytics, localization, cloud, subscription, time-limit, and sensory services.
tags: [services, contracts, boundaries, concurrency]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# Rule

Views send intent; services own cross-feature behavior and persistence. Keep service actor ownership
explicit under Swift 6 and inject services through `AppServices` so logic can be tested with fakes.

# Contracts

| Service | Owns | Must not do |
|---|---|---|
| User | Create/restore local parent record, selected language, cached status | Require network for first play; store PIN |
| Game progress | Load/save one record per user/game; local-first updates | Persist SpriteKit frame state; block on cloud |
| Time limit | Daily per-game usage, remaining time, warning, session count | Terminate the app process |
| Analytics | Local event queue and parent usage summaries | Upload before provider/consent approval; collect child identity |
| Localization | Selected `AppLanguage` and locale injection | Implement manual string tables/lookups |
| Cloud | Drain pending private records, observe account/connectivity, resolve conflicts | Use public database for parental data; gate gameplay |
| Subscription | StoreKit products and verified current entitlement | Trust mutable cache, hardcoded price, or local activation |
| Sensory feedback | Parent settings for the voice, music, effects and haptics channels, the one-time setup flag, and `route(_:_:)`, which lets an output through only when its channel is on (game events: sound → effects, haptic → haptics); `playEffect(_:)` plays only an event's sound | Make gameplay depend on output; turn a channel on without a parent |
| Voice | `VoiceService.speak(_:)`: a `Speakable` syllable by syllable (0.35 s gaps), then whole, as an `AsyncStream` of part-start events; each part from the parent recording, then a bundled one, then Russian TTS; nothing with the voice channel off, and it stops before the next part when the channel is turned off; a part that cannot play ends the stream with `.failed`; `isSpeaking` is the signal music ducks under; cancelling the consumer stops the voice | Store or transmit audio; speak with the voice channel off; leave a cancelled utterance playing |
| Music | `MusicService.playMotif(_:)` (MIDI notes), `startBed()`, `stopBed()`: soft synthesized pentatonic tones, fading in from silence, soft-limited to `MusicPolicy.maxVolume`; ducks to `duckFactor` while `VoiceService.isSpeaking`; with the music channel off nothing plays, and turning it off fades out and stops the bed | Start loud; play with the music channel off; allocate or wait on the audio thread |
| Microphone | `MicrophoneService.listenOnce(echo:)`: one utterance's `ListeningEvent`s (`started`, `level`, `ended(summary)`) — never samples — then the echo, pitched up, from an in-memory ring of at most 5 s that is then discarded (a failed echo ends with `echoFailed`; a microphone that cannot start gives `inputFailed`, never silence); a new call waits for the previous input to stop; only through an open `MicrophoneAccess` (closed in production until KG-070); half-duplex | Store, log or send her audio; listen with the gate closed; hear the app's own voice or music |
| Haptics | `HapticService.play(_:)`: the tick, soft success, rumble and footstep Core Haptics patterns, behind the haptics channel; a no-op, with no engine created, on hardware without haptics (every iPad) | Carry information only through haptics; play with the channel off |
| API | `APIService` actor over generated `KidsGamesAPIClient`: reads `APIEnvironment` from Info.plist (`API.xcconfig`), injects publishable-key headers, applies a 10 s timeout, and maps every failure to `APIOutcome.unavailable` | Send any request when unconfigured; bundle a secret key; block gameplay or show network errors to children |

# Required behavior

- User bootstrap and progress writes succeed locally while offline.
- Progress saves on meaningful completion, exit, background, or bounded checkpoint, not every frame.
- Cloud conflict policy is latest `lastUpdatedDate` per record until a feature defines a safer merge.
- Cloud change streams use structured concurrency (`AsyncSequence`/`AsyncStream`), not unsafe
  non-Sendable escaping callbacks.
- A service that bridges a callback API (a delegate, a completion handler, an audio tap) or keeps a
  long-lived `Task` resumes every continuation exactly once on every path, cancellation included,
  finishes its streams when their consumer is cancelled, and stores and cancels its tasks. It has a
  cancellation test (`expectFinishesAfterCancellation`, [testing](/engineering/testing.md)). A
  continuation or `Task.detached` in app code needs a reviewed `conv:allow` (KG-045).
- Subscription listens for transaction updates and handles verified purchase, pending, cancellation,
  expiration, revocation, restore, and offline cached presentation.
- Time-limit expiry ends the current game gently and returns to the menu; launch remains blocked
  until the daily reset or parent change.
- Errors exposed to children are calm and nontechnical. Operational details stay in protected logs.

# Current state

User, progress, time-limit, localization, and local analytics behavior exist. Cloud is
`LocalOnlyCloudKitService`; subscription activation is a prototype and is not a purchase. See
[implementation status](/features/implementation-status.md).

# Related

[Persistence](/architecture/persistence.md) owns stores and sync fields.
[Privacy](/architecture/privacy.md) owns transmission permission. Copy implementations only after
checking [the repository map](/reference/repo-map.md).
