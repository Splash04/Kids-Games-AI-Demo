//
//  AdultCheckView.swift
//  KidsGamesApp
//
//  The two-step adult check (KG-094, PD-07) in front of a PIN reset and the first PIN: a number in
//  words typed as digits, then a sum of two numbers in words. Words follow the app's language. A
//  wrong answer draws a new question and a wait that survives closing the sheet. The OK button is
//  shown only with an answer and outside a wait, never disabled (contrast audit).
//

import SwiftUI

struct AdultCheckView: View {
    let forReset: Bool
    let onPassed: () -> Void
    let onCancel: () -> Void

    @Environment(\.locale) private var locale
    @State private var progress: AdultCheckProgress
    @State private var question: AdultCheckQuestion?
    @State private var answer = ""
    @State private var showWrong = false
    private let store: AdultCheckStore

    /// `question` fixes the first question (snapshots); otherwise one is drawn in the app's language.
    init(
        forReset: Bool, store: AdultCheckStore = AdultCheckStore(), question: AdultCheckQuestion? = nil,
        onPassed: @escaping () -> Void, onCancel: @escaping () -> Void
    ) {
        self.forReset = forReset
        self.store = store
        self.onPassed = onPassed
        self.onCancel = onCancel
        var progress = store.load()
        if let question { progress.step = question.step }
        _progress = State(initialValue: progress)
        _question = State(initialValue: question)
    }

    var body: some View {
        VStack(spacing: 20) {
            Text("parent.check.title")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(progress.step == .readNumber ? "parent.check.readNumber" : "parent.check.addition")
                .font(.body)
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
            prompt
            TextField("parent.check.answer", text: $answer)
                .keyboardType(.numberPad)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
                .accessibilityIdentifier("adultcheck.answer")
                .onChange(of: answer) { _, value in
                    let digits = String(value.filter { $0.isASCII && $0.isWholeNumber }.prefix(AdultCheck.maxAnswerDigits))
                    if digits != value { answer = digits }
                }
            if showWrong {
                Text("parent.check.wrong")
                    .font(.body)
                    .foregroundStyle(Color.kgText)
                    .multilineTextAlignment(.center)
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                actions(at: context.date)
            }
        }
        .padding(24)
        .frame(maxWidth: 420)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("adultcheck.screen")
        .onAppear {
            if question == nil { question = makeQuestion(progress.step) }
        }
    }

    @ViewBuilder
    private var prompt: some View {
        if let question {
            Group {
                if question.spelled.count == 2 {
                    Text("parent.check.plus \(question.spelled[0]) \(question.spelled[1])")
                } else {
                    Text(verbatim: question.spelled.first ?? "")
                }
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.kgText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("adultcheck.prompt")
        }
    }

    @ViewBuilder
    private func actions(at now: Date) -> some View {
        VStack(spacing: 12) {
            if let waitUntil = progress.waitUntil, progress.isWaiting(at: now) {
                Text("parent.check.wait \(Int(waitUntil.timeIntervalSince(now).rounded(.up)))")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(Color.kgText)
                    .multilineTextAlignment(.center)
            } else if !answer.isEmpty {
                Button("common.ok") { submit() }
                    .buttonStyle(KGChunkyButtonStyle())
                    .accessibilityIdentifier("adultcheck.ok")
            }
            if forReset {
                Button("common.cancel") { onCancel() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.kgText)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("adultcheck.cancel")
            }
        }
    }

    private func submit() {
        guard let question, let value = Int(answer) else { return }
        answer = ""
        switch progress.answer(value, to: question, at: Date()) {
        case .passed:
            store.clear()
            onPassed()
        case .nextStep:
            showWrong = false
            store.save(progress)
            self.question = makeQuestion(progress.step)
        case .wrong:
            showWrong = true
            store.save(progress)
            self.question = makeQuestion(progress.step)
        }
    }

    /// A question in the app's language; English when the system cannot spell numbers in it.
    private func makeQuestion(_ step: AdultCheckStep) -> AdultCheckQuestion? {
        var generator = SystemRandomNumberGenerator()
        return AdultCheck.question(step, locale: locale, using: &generator)
            ?? AdultCheck.question(step, locale: Locale(identifier: "en"), using: &generator)
    }
}

#Preview {
    AdultCheckView(forReset: true, onPassed: {}, onCancel: {})
}
