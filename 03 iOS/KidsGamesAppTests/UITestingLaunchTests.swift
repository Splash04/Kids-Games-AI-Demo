//
//  UITestingLaunchTests.swift
//  KidsGamesAppTests
//
//  The UI smoke run's launch flags (KG-035): parsed in DEBUG, ignored in release.
//

@testable import KidsGamesApp
import Testing

struct UITestingLaunchTests {
    #if DEBUG
    @Test func noFlagsLeavesTheAppNormal() {
        let launch = UITestingLaunch.parse(["KidsGamesApp", "-AppleLanguages", "(en)"])
        #expect(!launch.isActive)
        #expect(!launch.unlockAll)
        #expect(!launch.presetCompanionName)
        #expect(!launch.companionDebug)
    }

    @Test func uiTestingAloneIsActiveAndLocked() {
        let launch = UITestingLaunch.parse(["-ui-testing"])
        #expect(launch.isActive)
        #expect(!launch.unlockAll)
        #expect(!launch.presetCompanionName)
    }

    @Test func companionNameFlagPresetsTheNameWithUITesting() {
        let launch = UITestingLaunch.parse(["-ui-testing", "-ui-testing-companion-name"])
        #expect(launch.isActive)
        #expect(launch.presetCompanionName)
        #expect(!launch.unlockAll)
    }

    @Test func companionNameFlagAloneIsIgnored() {
        let launch = UITestingLaunch.parse(["-ui-testing-companion-name"])
        #expect(!launch.isActive)
        #expect(!launch.presetCompanionName)
    }

    @Test func bothFlagsUnlockEverything() {
        let launch = UITestingLaunch.parse(["-ui-testing", "-ui-testing-unlock-all"])
        #expect(launch.isActive)
        #expect(launch.unlockAll)
    }

    @Test func unlockAllAloneIsIgnored() {
        let launch = UITestingLaunch.parse(["-ui-testing-unlock-all"])
        #expect(!launch.isActive)
        #expect(!launch.unlockAll)
    }

    @Test func companionDebugWorksWithoutUITesting() {
        let launch = UITestingLaunch.parse(["-companion-debug"])
        #expect(launch.companionDebug)
        #expect(!launch.isActive)
        #expect(UITestingLaunch.parse(["-ui-testing", "-companion-debug"]).companionDebug)
    }

    @Test func unknownFlagsAreIgnored() {
        let launch = UITestingLaunch.parse(["-ui-testing-something-else", "-ui-test"])
        #expect(!launch.isActive)
        #expect(!launch.unlockAll)
    }
    #else
    @Test func releaseIgnoresEveryFlag() {
        let launch = UITestingLaunch.parse(
            ["-ui-testing", "-ui-testing-unlock-all", "-ui-testing-companion-name", "-companion-debug"])
        #expect(!launch.companionDebug)
        #expect(!launch.isActive)
        #expect(!launch.unlockAll)
        #expect(!launch.presetCompanionName)
    }
    #endif
}
