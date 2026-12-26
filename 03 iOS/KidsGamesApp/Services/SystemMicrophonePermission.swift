//
//  SystemMicrophonePermission.swift
//  KidsGamesApp
//
//  iOS's record permission through AVAudioApplication (KG-070). Only `MicrophoneSettingsService.turnOn`,
//  called from the parent area's microphone screen, ever asks; the yard and the games never do.
//

import AVFoundation

struct SystemMicrophonePermission: MicrophonePermission {
    var status: MicrophonePermissionStatus {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .undetermined
        }
    }

    func request() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }
}
