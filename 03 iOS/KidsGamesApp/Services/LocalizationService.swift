//
//  LocalizationService.swift
//  KidsGamesApp
//
//  Multi-language support — see .okf/engineering/localization.md.
//  Strings live in Resources/Localizable.xcstrings (String
//  Catalog); this service only manages the selected language, which the app
//  applies via the SwiftUI `\.locale` environment.
//

import Foundation
import Observation

enum AppLanguage: String, CaseIterable, Identifiable {
    case russian = "ru"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt"

    var id: String { rawValue }

    /// Native-language display name (shown in the parent language picker).
    var displayName: String {
        switch self {
        case .russian: "Русский"
        case .english: "English"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        case .portuguese: "Português"
        }
    }

    static var deviceDefault: AppLanguage {
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return AppLanguage(rawValue: code) ?? .english
    }
}

@Observable
final class DefaultLocalizationService {
    private let userService: DefaultUserService
    private(set) var currentLanguage: AppLanguage = .deviceDefault

    init(userService: DefaultUserService) {
        self.userService = userService
    }

    /// Applies the language persisted on the User record (call after
    /// `createOrRestoreUser()`).
    func loadSavedLanguage() {
        if let code = userService.currentUser?.languageCode,
           let language = AppLanguage(rawValue: code) {
            currentLanguage = language
        }
    }

    func setLanguage(_ language: AppLanguage) {
        currentLanguage = language
        userService.currentUser?.languageCode = language.rawValue
        try? userService.save()
    }
}
