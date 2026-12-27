//
//  PINAuthView.swift
//  KidsGamesApp
//
//  PIN gate for Parent Controls (Feature 5). First run passes the adult check, then walks through
//  create + confirm; afterwards it verifies against the Keychain hash. 5 wrong attempts lock entry
//  for 1 minute (spec). «Забыли PIN?» resets the PIN behind the same adult check (KG-094, PD-07).
//

import SwiftUI

/// Wraps protected content behind the PIN. Shown inside the settings sheet.
struct PINGateView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var unlocked = false

    var body: some View {
        if unlocked {
            content
        } else {
            PINAuthView { unlocked = true }
        }
    }
}

/// Pushed from Parent Controls (already behind `PINGateView`) to set a new PIN directly.
struct ChangePINView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PINAuthView(startsInCreateMode: true) { dismiss() }
            .navigationTitle(Text("parent.pin.change"))
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct PINAuthView: View {
    let startsInCreateMode: Bool
    let onSuccess: () -> Void

    init(startsInCreateMode: Bool = false, onSuccess: @escaping () -> Void) {
        self.startsInCreateMode = startsInCreateMode
        self.onSuccess = onSuccess
        _mode = State(initialValue: startsInCreateMode ? .create : (PINStore.isPINSet ? .enter : .adultCheck(forReset: false)))
    }

    private enum Mode {
        /// The adult check before the first PIN, or before a reset of a forgotten one.
        case adultCheck(forReset: Bool)
        case create
        case confirm(first: String)
        case enter
    }

    private static let pinLength = 4
    private static let maxAttempts = 5
    private static let lockoutSeconds: TimeInterval = 60

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode: Mode
    @State private var input = ""
    @State private var failedAttempts = 0
    @State private var lockedUntil: Date?
    @State private var showError = false

    private var isLockedOut: Bool {
        if let lockedUntil { return lockedUntil > .now }
        return false
    }

    var body: some View {
        Group {
            if case let .adultCheck(forReset) = mode {
                AdultCheckView(
                    forReset: forReset,
                    onPassed: { checkPassed(forReset: forReset) },
                    onCancel: { transition(to: .enter) })
                .transition(stepTransition)
            } else {
                pinEntry
                    .transition(stepTransition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if case .adultCheck = mode, !UITestingLaunch.current.isActive {
                ZStack {
                    Color.kgBackground.ignoresSafeArea()
                    KGBackdrop().opacity(0.65)
                }
                .allowsHitTesting(false)
            } else {
                Color.kgBackground.ignoresSafeArea()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pin.sheet")
    }

    private var pinEntry: some View {
        VStack(spacing: 24) {
            Text(titleKey)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .accessibilityAddTraits(.isHeader)

            dots

            if showError {
                Text("parent.pin.wrong")
                    .font(.body)
                    .foregroundStyle(Color.kgError)
            }
            if isLockedOut {
                Text("parent.pin.lockedOut")
                    .font(.body)
                    .foregroundStyle(Color.kgError)
                    .multilineTextAlignment(.center)
            }

            keypad
                .disabled(isLockedOut)
                .opacity(isLockedOut ? 0.4 : 1)

            // Always offered while entering, the lockout included: only the keypad waits.
            if case .enter = mode {
                Button("parent.pin.forgot") {
                    input = ""
                    showError = false
                    transition(to: .adultCheck(forReset: true))
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .underline()
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("pin.forgot")
            }
        }
        .padding(24)
        .frame(maxWidth: 360)
    }

    private var titleKey: LocalizedStringKey {
        switch mode {
        case .adultCheck: "parent.check.title"
        case .create: "parent.pin.create"
        case .confirm: "parent.pin.confirm"
        case .enter: "parent.pin.enter"
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion || UITestingLaunch.current.isActive {
            return .identity
        }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.96)).combined(with: .offset(y: 12)),
            removal: .opacity.combined(with: .scale(scale: 0.98))
        )
    }

    private func transition(to next: Mode) {
        if reduceMotion || UITestingLaunch.current.isActive {
            mode = next
        } else {
            withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
                mode = next
            }
        }
    }

    /// The adult passed: a reset forgets only the PIN (KG-094), then a new one is created.
    private func checkPassed(forReset: Bool) {
        if forReset { PINStore.reset() }
        failedAttempts = 0
        lockedUntil = nil
        showError = false
        input = ""
        transition(to: .create)
    }

    private var dots: some View {
        HStack(spacing: 16) {
            ForEach(0..<Self.pinLength, id: \.self) { index in
                Circle()
                    .fill(index < input.count ? Color.kgPrimary : Color.kgPrimary.opacity(0.2))
                    .frame(width: 18, height: 18)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("parent.pin.enter"))
        .accessibilityValue("\(input.count)/\(Self.pinLength)")
    }

    private var keypad: some View {
        VStack(spacing: 12) {
            ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]], id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { digit in
                        keypadButton(digit) { append(digit) }
                    }
                }
            }
            HStack(spacing: 12) {
                Color.clear.frame(width: 72, height: 56)
                keypadButton("0") { append("0") }
                Button {
                    if !input.isEmpty { input.removeLast() }
                } label: {
                    Image(systemName: "delete.backward.fill")
                        .font(.title2)
                        .foregroundStyle(Color.kgText)
                        .frame(width: 72, height: 56)
                }
                .buttonStyle(KGButtonStyle())
                .accessibilityLabel(Text("common.delete"))
            }
        }
    }

    private func keypadButton(_ digit: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(digit)
                .font(.title.weight(.semibold))
                .foregroundStyle(Color.kgText)
                .frame(width: 72, height: 56)
                .background(RoundedRectangle(cornerRadius: 14).fill(.white))
        }
        .buttonStyle(KGButtonStyle())
    }

    private func append(_ digit: String) {
        guard input.count < Self.pinLength else { return }
        showError = false
        input.append(digit)
        guard input.count == Self.pinLength else { return }
        submit()
    }

    private func submit() {
        switch mode {
        case .adultCheck:
            // The keypad is not on screen during the check.
            input = ""
        case .create:
            mode = .confirm(first: input)
            input = ""
        case .confirm(let first):
            if input == first {
                PINStore.setPIN(input)
                onSuccess()
            } else {
                showError = true
                mode = .create
                input = ""
            }
        case .enter:
            if PINStore.validate(input) {
                onSuccess()
            } else {
                failedAttempts += 1
                showError = true
                input = ""
                if failedAttempts >= Self.maxAttempts {
                    lockedUntil = Date().addingTimeInterval(Self.lockoutSeconds)
                    failedAttempts = 0
                    Task {
                        try? await Task.sleep(for: .seconds(Self.lockoutSeconds))
                        lockedUntil = nil
                    }
                }
            }
        }
    }
}

#Preview {
    PINAuthView {}
}
