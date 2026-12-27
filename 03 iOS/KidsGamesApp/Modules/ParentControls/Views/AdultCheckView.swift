//
//  AdultCheckView.swift
//  KidsGamesApp
//
//  The two-step adult check (KG-094, PD-07) in front of a PIN reset and the first PIN: a number in
//  words typed as digits, then a sum of two numbers in words. Words follow the app's language. A
//  wrong answer draws a new question and a wait that survives closing the sheet. Styled with the
//  play-style kit; the OK button stays visible and switches between disabled and enabled so the
//  layout never jumps while typing.
//

import SwiftUI

struct AdultCheckView: View {
    let forReset: Bool
    let onPassed: () -> Void
    let onCancel: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.kgLayout) private var layout
    @FocusState private var isAnswerFocused: Bool
    @State private var progress: AdultCheckProgress
    @State private var question: AdultCheckQuestion?
    @State private var answer = ""
    @State private var showWrong = false
    @State private var isDismissing = false
    @State private var focusTask: Task<Void, Never>?
    @State private var dismissTask: Task<Void, Never>?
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
        VStack(spacing: 14) {
            headerBadge

            VStack(spacing: 4) {
                Text("parent.check.title")
                    .font(.kgTitle)
                    .foregroundStyle(Color.kgText)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(progress.step == .readNumber ? "parent.check.readNumber" : "parent.check.addition")
                    .font(.kgBody)
                    .foregroundStyle(Color.kgText.opacity(0.75))
                    .multilineTextAlignment(.center)
            }

            promptCard

            answerField

            TimelineView(.periodic(from: .now, by: 1)) { context in
                actions(at: context.date)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: 420)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("adultcheck.screen")
        .onAppear {
            if question == nil { question = makeQuestion(progress.step) }
            // Only auto-focus after an explicit "Forgot PIN?" tap so the initial sheet stays swipe-dismissable.
            guard forReset else { return }
            focusTask?.cancel()
            focusTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, !isDismissing else { return }
                isAnswerFocused = true
            }
        }
        .onDisappear {
            focusTask?.cancel()
            dismissTask?.cancel()
        }
    }

    private var headerBadge: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Image(systemName: "lock.shield.fill")
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(Color.kgText)
            .frame(width: 52, height: 52)
            .background {
                shape.fill(LinearGradient(colors: [KGHue.sky.light, KGHue.sky.base], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: .center),
                            lineWidth: 2
                        )
                    }
            }
            .background { shape.fill(KGHue.sky.deep).offset(y: 4) }
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var promptCard: some View {
        if let question {
            let shape = RoundedRectangle(cornerRadius: layout.cornerRadius, style: .continuous)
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
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background {
                shape.fill(.white.opacity(0.78))
                    .overlay { shape.strokeBorder(KGHue.sky.base.opacity(0.35), lineWidth: 2) }
            }
            .accessibilityIdentifier("adultcheck.prompt")
        }
    }

    private var answerField: some View {
        let shape = RoundedRectangle(cornerRadius: layout.cornerRadius, style: .continuous)
        let accent = isAnswerFocused ? KGHue.sky.base : KGHue.fog.base
        let lip = isAnswerFocused ? KGHue.sky.deep.opacity(0.45) : KGHue.fog.deep.opacity(0.35)
        return TextField("parent.check.answer", text: $answer)
            .focused($isAnswerFocused)
            .keyboardType(.numberPad)
            .font(.kgTitle.monospacedDigit())
            .foregroundStyle(Color.kgText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .frame(maxWidth: 240, minHeight: layout.buttonHeight)
            .background {
                shape.fill(.white.opacity(0.92))
                    .overlay { shape.strokeBorder(accent, lineWidth: isAnswerFocused ? 3 : 2) }
            }
            .background { shape.fill(lip).offset(y: 4) }
            .padding(.bottom, 4)
            .accessibilityIdentifier("adultcheck.answer")
            .onChange(of: answer) { _, value in
                let digits = String(value.filter { $0.isASCII && $0.isWholeNumber }.prefix(AdultCheck.maxAnswerDigits))
                if digits != value { answer = digits }
            }
    }

    private func actions(at now: Date) -> some View {
        let waiting = progress.isWaiting(at: now)
        let canSubmit = !answer.isEmpty && !waiting
        return VStack(spacing: 12) {
            Group {
                if let waitUntil = progress.waitUntil, waiting {
                    Label {
                        Text("parent.check.wait \(Int(waitUntil.timeIntervalSince(now).rounded(.up)))")
                            .monospacedDigit()
                    } icon: {
                        Image(systemName: "clock.fill")
                    }
                    .foregroundStyle(Color.kgText)
                } else if showWrong {
                    Label {
                        Text("parent.check.wrong")
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                    }
                    .foregroundStyle(Color.kgError)
                } else {
                    Text(verbatim: " ").accessibilityHidden(true)
                }
            }
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .frame(minHeight: 24)

            HStack(spacing: 12) {
                if forReset {
                    Button {
                        dismissKeyboardAndRun(onCancel)
                    } label: {
                        Text("common.cancel")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.kgChunky(.sky))
                    .disabled(isDismissing)
                    .accessibilityIdentifier("adultcheck.cancel")
                }

                Button {
                    submit()
                } label: {
                    Text("common.ok")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.kgChunky(.mint))
                .disabled(!canSubmit || isDismissing)
                .accessibilityIdentifier("adultcheck.ok")
            }
            .frame(maxWidth: forReset ? 320 : 240)
        }
    }

    private func dismissKeyboardAndRun(_ action: @escaping () -> Void) {
        guard !isDismissing else { return }
        isDismissing = true
        focusTask?.cancel()
        isAnswerFocused = false
        dismissTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    private func submit() {
        guard !isDismissing, let question, let value = Int(answer) else { return }
        answer = ""
        switch progress.answer(value, to: question, at: Date()) {
        case .passed:
            store.clear()
            dismissKeyboardAndRun(onPassed)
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
