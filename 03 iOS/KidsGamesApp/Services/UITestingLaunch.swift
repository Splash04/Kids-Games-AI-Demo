//
//  UITestingLaunch.swift
//  KidsGamesApp
//
//  Launch flags for the UI smoke run (KG-035). They exist only in DEBUG builds: the release build
//  compiles the inactive stub below, so no release binary can be put into this mode.
//
//  -ui-testing             an in-memory store (no child data), UIKit animations off, and the free tier
//                          (no first-launch trial), so Runner, Color Match, Bubble Garden and Crystal
//                          Pop are locked
//  -ui-testing-unlock-all  with -ui-testing: the subscription reports active, so locked games open
//  -ui-testing-companion-name  with -ui-testing: the dog is already named «Бим», so the app opens
//                          on the home screen instead of the first-launch name picker
//  -companion-debug        the yard shows the companion's last decision and its reasons (KG-083);
//                          works without -ui-testing, as it touches no store
//

import Foundation

#if DEBUG
struct UITestingLaunch: Equatable {
    let isActive: Bool
    let unlockAll: Bool
    let presetCompanionName: Bool
    let companionDebug: Bool

    /// The flags this process was launched with.
    static let current = parse(ProcessInfo.processInfo.arguments)

    /// `-ui-testing-unlock-all` counts only together with `-ui-testing`, which is what puts the app
    /// on an in-memory store; on its own it would unlock games over the real store.
    static func parse(_ arguments: [String]) -> UITestingLaunch {
        let active = arguments.contains("-ui-testing")
        return UITestingLaunch(
            isActive: active,
            unlockAll: active && arguments.contains("-ui-testing-unlock-all"),
            presetCompanionName: active && arguments.contains("-ui-testing-companion-name"),
            companionDebug: arguments.contains("-companion-debug")
        )
    }
}
#else
struct UITestingLaunch: Equatable {
    let isActive = false
    let unlockAll = false
    let presetCompanionName = false
    let companionDebug = false

    static let current = UITestingLaunch()

    /// Release ignores every argument.
    static func parse(_ arguments: [String]) -> UITestingLaunch { UITestingLaunch() }
}
#endif
