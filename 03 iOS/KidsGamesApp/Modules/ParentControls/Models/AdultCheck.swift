//
//  AdultCheck.swift
//  KidsGamesApp
//
//  The adult check in front of a PIN reset and the first PIN (KG-094, PD-07): a 4-digit number
//  written in words, typed as digits, then an addition with a carry written in words, typed as the
//  sum. The words come from the system's spell-out in the app's language, so every app language
//  works without a table. A wrong answer draws a new question and waits longer each time.
//  Pure logic: time and randomness are passed in. Contract: .okf/features/parent-controls.md.
//

import Foundation

nonisolated enum AdultCheckStep: Int, Equatable, Sendable {
    case readNumber, addition
}

nonisolated struct AdultCheckQuestion: Equatable, Sendable {
    let step: AdultCheckStep
    /// The numbers in words: one for reading, the two addends for the sum.
    let spelled: [String]
    let answer: Int
}

nonisolated enum AdultCheck {
    static let readRange = 1000...9999
    static let addendRange = 100...499
    /// Seconds to wait after the 1st, 2nd and every later wrong answer.
    static let waits: [TimeInterval] = [30, 60, 300]
    /// The longest answer accepted (two 3-digit addends sum to at most 4 digits).
    static let maxAnswerDigits = 5

    /// `value` in words in `locale`'s language; nil when the system cannot spell it.
    static func spell(_ value: Int, locale: Locale) -> String? {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = locale
        return formatter.string(from: NSNumber(value: value))
    }

    static func question(
        _ step: AdultCheckStep, locale: Locale, using generator: inout some RandomNumberGenerator
    ) -> AdultCheckQuestion? {
        switch step {
        case .readNumber:
            let value = Int.random(in: readRange, using: &generator)
            return spell(value, locale: locale).map { AdultCheckQuestion(step: step, spelled: [$0], answer: value) }
        case .addition:
            // The ones digits always carry: the first's is 1-9 and the second's at least 10 minus it.
            let tens = addendRange.lowerBound / 10...addendRange.upperBound / 10
            let firstOnes = Int.random(in: 1...9, using: &generator)
            let first = Int.random(in: tens, using: &generator) * 10 + firstOnes
            let second = Int.random(in: tens, using: &generator) * 10
                + Int.random(in: (10 - firstOnes)...9, using: &generator)
            guard let firstWords = spell(first, locale: locale),
                  let secondWords = spell(second, locale: locale) else { return nil }
            return AdultCheckQuestion(step: step, spelled: [firstWords, secondWords], answer: first + second)
        }
    }

    static func wait(afterFailures failures: Int) -> TimeInterval {
        waits[min(max(failures, 1), waits.count) - 1]
    }
}

/// Where a check stands: the step, the wrong answers so far and the end of the current wait.
nonisolated struct AdultCheckProgress: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case nextStep
        case passed
        /// Wrong, or answered while still waiting: no answer counts until this moment.
        case wrong(waitUntil: Date)
    }

    var step: AdultCheckStep = .readNumber
    var failures = 0
    var waitUntil: Date?

    func isWaiting(at now: Date) -> Bool {
        waitUntil.map { now < $0 } ?? false
    }

    mutating func answer(_ value: Int, to question: AdultCheckQuestion, at now: Date) -> Outcome {
        if let waitUntil, now < waitUntil { return .wrong(waitUntil: waitUntil) }
        guard value == question.answer, question.step == step else {
            failures += 1
            let until = now.addingTimeInterval(AdultCheck.wait(afterFailures: failures))
            waitUntil = until
            return .wrong(waitUntil: until)
        }
        waitUntil = nil
        switch step {
        case .readNumber:
            step = .addition
            return .nextStep
        case .addition:
            failures = 0
            return .passed
        }
    }
}
