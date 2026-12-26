---
type: Feature
title: Parent controls
description: Parent gate, PIN security, time limits, usage history, language, feedback, errors, and tests.
tags: [parent-controls, pin, usage, limits]
generated:
  by: ai:opencode
  at: 2026-08-31T00:00:00Z
---

# Contract

Parent-only settings require a PIN or approved biometric gate. The panel edits per-game daily limits,
shows today and recent usage, changes language, controls optional sensory feedback, manages
subscription, and may queue feedback.

# Security

Store only a salted derived PIN value in Keychain. Never place credentials in SwiftData, CloudKit,
UserDefaults, logs, screenshots, or prompts. After five failed attempts, lock for one minute; lockout
must survive sheet dismissal and app restart before release. `PD-07` owns derivation, reset, and
recovery policy. Errors permit safe retry without revealing credential details.

**Microphone (KG-070).** «Звук и касания» → «Микрофон» opens a screen that says in plain words what the
microphone does and holds the switch (off by default). Turning it on asks iOS for the record permission
there and only there; a refusal keeps it off and offers «Открыть Настройки». Rules:
[privacy](/architecture/privacy.md).

**Subscription (KG-013).** A «Подписка» section shows whether the subscription is active, in its
free trial or absent, and offers Manage Subscription (StoreKit's sheet) and Restore Purchases.

**Payment simulation (KG-096, DEBUG builds only).** The last section, «Отладка: оплата», switches the
subscription between real, subscribed and free on this device; release builds do not contain it
([subscription](/features/subscription.md)).

**Home without the yard (KG-095, `PD-15`).** The «Питомец» section has «Двор с питомцем — главный
экран», on by default. Off, the app opens straight on the game grid; the choice (`User.yardHomeEnabled`,
SchemaV6, `HomeSettingsService`) is stored only when the parent area closes, and only if the parent
touched it, so the home screen never changes under the open sheet.

**Reset and first PIN (KG-094, `PD-07`).** «Забыли PIN?» is always on the PIN screen, the lockout
included, and the first PIN is created only after the same adult check (`Models/AdultCheck.swift`,
`Views/AdultCheckView.swift`). Two steps in the app's language, words from the system's spell-out:
a 4-digit number typed as digits, then two 3-digit numbers whose ones digits carry, typed as the sum.
A wrong answer draws a new question and waits 30 s, 1 min, then 5 min; `AdultCheckStore` keeps the
count and the wait in the Keychain beside the PIN (no required-reason API), so closing the sheet or
reinstalling skips nothing.
Passing a reset deletes only the Keychain PIN (`PINStore.reset()`), then a new PIN is created and
confirmed; progress, the companion, settings and limits are untouched.

# Time limits

Limits may be unlimited or positive minutes per game. Count actual session duration by calendar day,
warn gently at the configured threshold, end an expired session to the menu, and block relaunch.
Reset based on local calendar-day boundaries and handle background/interruption without double count.

# Usage, language, feedback

Show current use and seven-day history with text/symbol as well as color. Language changes immediately
and persists. Feedback defaults to saving locally on the device (`consentGranted == false`); with
explicit per-item consent it uploads through `POST /feedback` (`FeedbackService`, KG-134), sends only
app version and OS version as device info, marks delivered strictly after HTTP 202, and supports
deleting saved or delivered items. Success copy distinguishes “saved on device” from “delivered”.

Voice, music, sound effects and haptics are separate parent-only toggles (`PD-14` in
[product decisions](/features/product-decisions.md)). On a new install only voice is on before setup;
an install updated from the two-toggle build keeps its saved sound-effects and haptics choices, because
migration never discards a parent's setting. The first time
a parent passes the PIN gate, a one-time “Sound and touch” step asks about each channel with all four
recommended on; Done stores the answers and opens the settings, where the four toggles stay
editable. Core game state never depends on any channel. The speech world still adds a voice studio
for recordings and a learning-insights screen with report export.

# Tests

Cover PIN create/confirm/validate, Keychain failures, persistent lockout/reset, limits and midnight,
session interruption, history, localization, feedback save failure, VoiceOver, and parent-gate bypass.
