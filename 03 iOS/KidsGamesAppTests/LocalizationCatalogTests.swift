//
//  LocalizationCatalogTests.swift
//  KidsGamesAppTests
//

import Foundation
@testable import KidsGamesApp
import Testing

struct LocalizationCatalogTests {
    private typealias Entry = [String: Any]

    /// Keys that carry an English value, with their localizations.
    private static func localizedEntries() throws -> [(name: String, localizations: Entry)] {
        let catalogURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../KidsGamesApp/Resources/Localizable.xcstrings")
            .standardized
        let data = try Data(contentsOf: catalogURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? Entry)
        let strings = try #require(root["strings"] as? [String: Entry])
        var entries: [(name: String, localizations: Entry)] = []
        for (name, entry) in strings {
            guard let localizations = entry["localizations"] as? Entry,
                  localizations["en"] != nil else { continue }
            entries.append((name, localizations))
        }
        return entries.sorted { $0.name < $1.name }
    }

    private static func values(of localization: Any?) -> [String] {
        guard let localization = localization as? Entry else { return [] }
        if let unit = localization["stringUnit"] as? Entry {
            return [unit["value"] as? String ?? ""]
        }
        let plural = (localization["variations"] as? Entry)?["plural"] as? [String: Entry] ?? [:]
        return plural.keys.sorted().map { (plural[$0]?["stringUnit"] as? Entry)?["value"] as? String ?? "" }
    }

    private static func specifiers(in text: String) -> [String] {
        let pattern = #"%(?:\d+\$)?(lld|ld|d|@|f)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range)
            .compactMap { Range($0.range(at: 1), in: text).map { "%" + String(text[$0]) } }
            .sorted()
    }

    @Test func everyEnglishKeyHasATranslatedRussianValue() throws {
        for (name, localizations) in try Self.localizedEntries() {
            let russian = try #require(localizations["ru"] as? Entry, "\(name) has no ru")
            var units: [Entry] = []
            if let unit = russian["stringUnit"] as? Entry {
                units = [unit]
            } else if let plural = (russian["variations"] as? Entry)?["plural"] as? [String: Entry] {
                units = plural.values.compactMap { $0["stringUnit"] as? Entry }
            }
            #expect(!units.isEmpty, "\(name) ru has no string unit")
            for unit in units {
                #expect(unit["state"] as? String == "translated", "\(name) ru is not translated")
                #expect(!((unit["value"] as? String) ?? "").isEmpty, "\(name) ru value is empty")
            }
        }
    }

    @Test func russianKeepsTheEnglishFormatSpecifiers() throws {
        for (name, localizations) in try Self.localizedEntries() {
            let english = try #require(Self.values(of: localizations["en"]).first)
            let expected = Self.specifiers(in: english)
            for value in Self.values(of: localizations["ru"]) {
                #expect(Self.specifiers(in: value) == expected, "\(name): \(value)")
            }
        }
    }

    @Test func russianPluralsDefineEveryCategory() throws {
        let categories: Set = ["one", "few", "many", "other"]
        var pluralCount = 0
        for (name, localizations) in try Self.localizedEntries() {
            let variations = (localizations["ru"] as? Entry)?["variations"] as? Entry
            guard let plural = variations?["plural"] as? [String: Entry] else { continue }
            pluralCount += 1
            #expect(Set(plural.keys) == categories, "\(name) plural categories")
        }
        #expect(pluralCount > 0)
    }

    @Test func russianIsTheFirstInterfaceLanguage() {
        #expect(AppLanguage.allCases.first == .russian)
        #expect(AppLanguage(rawValue: "ru") == .russian)
        #expect(AppLanguage.russian.displayName == "Русский")
    }
}
