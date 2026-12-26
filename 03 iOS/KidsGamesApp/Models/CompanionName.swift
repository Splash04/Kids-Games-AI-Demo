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

    /// Famous film and cartoon dogs, in the order the picker shows them.
    static let famous = [
        "Бим", "Шарик", "Мухтар", "Рекс", "Хатико", "Лесси", "Бетховен",
        "Балто", "Белка", "Стрелка", "Каштанка", "Барбос", "Лаки"
    ]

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
