//
//  Publisher+SinkConcurrent.swift
//  KidsGamesApp
//
//  Safe Combine bridge under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (KG-120).
//

import Combine

extension Publisher where Failure == Never {
    /// Subscribes to a publisher using a `@Sendable` closure so it never inherits
    /// implicit `@MainActor` isolation.
    ///
    /// Under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, an unannotated closure passed
    /// to `sink(receiveValue:)` inherits `@MainActor` isolation and Swift inserts a
    /// runtime executor assertion. When a pre-concurrency publisher (or `receive(on:)`)
    /// emits on a background queue, the app crashes in `_dispatch_assert_queue_fail`
    /// with no compile-time warning.
    ///
    /// Use `sinkConcurrent` and hop explicitly to `Task { @MainActor in ... }` when
    /// mutating UI state. See `.okf/engineering/swift-concurrency.md`.
    nonisolated func sinkConcurrent(
        receiveValue: @escaping @Sendable (Output) -> Void
    ) -> AnyCancellable {
        sink(receiveValue: receiveValue)
    }
}
