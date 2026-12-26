//
//  MicrophoneSettings.swift
//  KidsGamesApp
//
//  The parent's microphone setting and the iOS record permission (KG-070). The setting lives on `User`
//  (`microphoneEnabled`, off by default); the permission is asked only from the parent area's
//  microphone screen, never in front of the child. `ParentMicrophoneAccess` opens the microphone only
//  when both say yes, and `MicrophoneService` reads it every time it would listen.
//  Rules: .okf/architecture/privacy.md.
//

import Foundation
import Observation

nonisolated enum MicrophonePermissionStatus: Equatable, Sendable {
    case undetermined
    case denied
    case granted
}

/// What turning the microphone on ended in.
nonisolated enum MicrophoneTurnOnResult: Equatable, Sendable {
    /// Permission granted and the setting stored on.
    case on
    /// iOS refused (now or before): the setting stays off.
    case denied
    /// iOS allowed it, but the setting could not be saved: it stays off and the parent is told.
    case notSaved
}

/// iOS's record permission, behind a protocol so tests never touch the real prompt.
protocol MicrophonePermission {
    var status: MicrophonePermissionStatus { get }
    /// Shows the iOS prompt when undetermined; true when granted.
    func request() async -> Bool
}

@MainActor
@Observable
final class MicrophoneSettingsService {
    private let userService: DefaultUserService
    @ObservationIgnored private let permission: MicrophonePermission
    @ObservationIgnored private let save: @MainActor () throws -> Void
    /// Bumped after a permission change so views re-read `permissionStatus`.
    private var permissionRevision = 0

    /// `save` writes the store; tests replace it to simulate a failed save.
    init(userService: DefaultUserService, permission: MicrophonePermission,
         save: (@MainActor () throws -> Void)? = nil) {
        self.userService = userService
        self.permission = permission
        self.save = save ?? { try userService.save() }
    }

    /// The parent's setting; off until turned on, and with no user yet.
    var enabled: Bool {
        userService.currentUser?.microphoneEnabled ?? false
    }

    var permissionStatus: MicrophonePermissionStatus {
        _ = permissionRevision
        return permission.status
    }

    /// The microphone may open: the parent turned it on and iOS allows it.
    var isAllowed: Bool {
        enabled && permission.status == .granted
    }

    /// Stores the setting. False when there is no user or the save fails; a failed save puts back only
    /// this field (never a shared-context rollback).
    @discardableResult
    func setEnabled(_ value: Bool) -> Bool {
        guard let user = userService.currentUser else { return false }
        let previous = user.microphoneEnabled
        user.microphoneEnabled = value
        do {
            try save()
            return true
        } catch {
            user.microphoneEnabled = previous
            return false
        }
    }

    /// A setting left on after iOS stopped allowing the microphone (revoked in Settings, or reset) is
    /// cleared, so allowing it again in Settings never resumes listening on its own: the parent turns it
    /// on again here. Run at launch (iOS relaunches the app after a revoke) and when the screen opens.
    func reconcile() {
        if enabled, permission.status != .granted { setEnabled(false) }
    }

    /// The parent turns the microphone on: asks iOS when it has not been asked, and stores the setting
    /// on only when the permission is granted.
    func turnOn() async -> MicrophoneTurnOnResult {
        if permission.status == .undetermined {
            _ = await permission.request()
            permissionRevision += 1
        }
        guard permission.status == .granted else { return .denied }
        return setEnabled(true) ? .on : .notSaved
    }
}

/// The production gate for `MicrophoneService`: the parent setting and the permission, read each time.
struct ParentMicrophoneAccess: MicrophoneAccess {
    let settings: MicrophoneSettingsService

    var isAllowed: Bool { settings.isAllowed }
}
