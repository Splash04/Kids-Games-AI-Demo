//
//  CancellationExpectation.swift
//  KidsGamesAppTests
//
//  KG-045: the one check that catches a leaked continuation. A continuation that is never resumed,
//  or work that ignores cancellation, compiles cleanly under Swift 6, passes every ordinary test and
//  keeps everything it captured alive for the life of the app. Cancelling the call and requiring it
//  to finish turns that slow leak into a failing test. Every service that bridges a callback API or
//  keeps a long-lived Task has one (service-contracts.md).
//

import Synchronization
import Testing

/// Starts `operation` in its own task, cancels that task after `delay`, and records an issue unless
/// the operation has finished within `limit` of the cancellation.
///
/// The default `limit` is the main-actor deadline (testing.md, KG-104). Swift Testing runs suites in
/// parallel and the snapshot suites hold the main actor for seconds, so a cancelled call that needs
/// the main actor to finish can wait that long. A call that honours cancellation still ends the wait
/// as soon as it finishes; only a leak waits out the limit.
///
/// It polls a completion flag instead of awaiting the task's value, so an operation that never
/// finishes cannot hang the test itself: the test fails at the limit and the suspended task is left
/// behind until the test process exits.
func expectFinishesAfterCancellation(
    within limit: Duration = .seconds(15),
    after delay: Duration = .milliseconds(50),
    sourceLocation: SourceLocation = #_sourceLocation,
    _ operation: @escaping @Sendable () async throws -> Void
) async {
    let finished = CompletionFlag()
    let task = Task {
        defer { finished.set() }
        _ = try? await operation()
    }
    try? await Task.sleep(for: delay)
    task.cancel()

    let clock = ContinuousClock()
    let deadline = clock.now + limit
    while !finished.isSet, clock.now < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
    if !finished.isSet {
        Issue.record(
            "Still running \(limit) after its task was cancelled: a continuation that is never resumed, or work that ignores cancellation, keeps everything it holds alive.",
            sourceLocation: sourceLocation
        )
    }
}

private final class CompletionFlag: Sendable {
    private let value = Atomic<Bool>(false)

    var isSet: Bool { value.load(ordering: .acquiring) }

    func set() { value.store(true, ordering: .releasing) }
}
