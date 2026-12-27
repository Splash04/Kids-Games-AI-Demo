//
//  CompanionName.swift
//  KidsGamesApp
//
//  The names a parent can give the companion dog, and the rule a typed name must meet (KG-089).
//  Pure logic: the name itself lives on `User` — see .okf/architecture/privacy.md.
//

import Foundation

nonisolated enum CompanionName {
    static let maxLength = 14

    /// Famous film and cartoon dogs, in the order the picker shows them (English defaults).
    static let famous = [
        "Buddy", "Max", "Charlie", "Rex", "Hachiko", "Lassie", "Beethoven",
        "Balto", "Bella", "Daisy", "Milo", "Cooper", "Lucky"
    ]

    /// String catalog keys for the suggested names, matching `famous` order.
    static let famousKeys = [
        "name.famous.bim", "name.famous.sharik", "name.famous.mukhtar", "name.famous.rex",
        "name.famous.hachiko", "name.famous.lassie", "name.famous.beethoven", "name.famous.balto",
        "name.famous.belka", "name.famous.strelka", "name.famous.kashtanka", "name.famous.barbos",
        "name.famous.lucky"
    ]

    /// Suggested dog names localized for `locale`, in the order the picker shows them.
    static func famous(in locale: Locale, bundle: Bundle = .main) -> [String] {
        // Resolve the locale's .lproj bundle once so in-app language switching and tests return the
        // requested language regardless of the system locale without 13× filesystem lookups.
        let localizedBundle: Bundle?
        if let lang = locale.language.languageCode?.identifier,
           let path = bundle.path(forResource: lang, ofType: "lproj") {
            localizedBundle = Bundle(path: path)
        } else {
            localizedBundle = nil
        }
        return famousKeys.map { key in
            if let localizedBundle {
                return localizedBundle.localizedString(forKey: key, value: nil, table: nil)
            }
            return String(localized: String.LocalizationValue(key), bundle: bundle, locale: locale)
        }
    }

    /// The trimmed name when it is 1 to 14 Cyrillic or Latin letters, spaces and hyphens with at least
    /// one letter and no double space; nil otherwise.
    static func normalized(_ raw: String) -> String? {
        // Composed form first, so a pasted «E» + combining accent counts as the letter «É».
        let name = raw.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= maxLength, !name.contains("  ") else { return nil }
        var hasLetter = false
        for scalar in name.unicodeScalars {
            if isLetter(scalar) {
                hasLetter = true
            } else if scalar != " " && scalar != "-" {
                return nil
            }
        }
        return hasLetter ? name : nil
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        guard scalar.properties.isAlphabetic else { return false }
        return switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x24F, 0x400...0x52F, 0x1E00...0x1EFF, 0xA640...0xA69F: true
        default: false
        }
    }
}
