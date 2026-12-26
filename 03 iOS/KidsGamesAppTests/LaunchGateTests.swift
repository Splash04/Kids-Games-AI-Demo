//
//  LaunchGateTests.swift
//  KidsGamesAppTests
//
//  What the app shows first (KG-089): the backdrop until the store is restored, the name picker until
//  the dog is named, then the home screen; a failed restore never blocks the child.
//

@testable import KidsGamesApp
import Testing

struct LaunchGateTests {
    @Test func notRestoredIsLoadingWhateverElseIsTrue() {
        #expect(LaunchGate.state(restored: false, hasUser: false, nameChosen: false) == .loading)
        #expect(LaunchGate.state(restored: false, hasUser: true, nameChosen: false) == .loading)
        #expect(LaunchGate.state(restored: false, hasUser: true, nameChosen: true) == .loading)
    }

    @Test func restoredUserWithoutANameNeedsOne() {
        #expect(LaunchGate.state(restored: true, hasUser: true, nameChosen: false) == .needsName)
    }

    @Test func restoredUserWithANameIsReady() {
        #expect(LaunchGate.state(restored: true, hasUser: true, nameChosen: true) == .ready)
    }

    @Test func failedRestoreWithNoUserIsReady() {
        #expect(LaunchGate.state(restored: true, hasUser: false, nameChosen: false) == .ready)
    }
}
