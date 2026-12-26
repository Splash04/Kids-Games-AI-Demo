//
//  CompanionNamePickerView.swift
//  KidsGamesApp
//
//  The first-launch step where the parent names the companion dog (KG-089): the dog, thirteen film and
//  cartoon names as big buttons, each spoken on touch, and «Своё имя» for a typed one. «Готово»
//  appears once the choice is valid. Shown once, before the home screen — see LaunchGate.
//

import SwiftUI

struct CompanionNamePickerView: View {
    @Environment(AppServices.self) private var services
    @State private var selection: Selection?
    @State private var customName = ""
    @State private var speaking: Task<Void, Never>?
    @FocusState private var fieldFocused: Bool

    private enum Selection: Equatable {
        case famous(Int)
        case custom
    }

    init(startsWithCustomEntry: Bool = false) {
        _selection = State(initialValue: startsWithCustomEntry ? .custom : nil)
        _customName = State(initialValue: startsWithCustomEntry ? "Тузик" : "")
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = KGLayout.make(for: proxy.size)
            ZStack {
                KGBackdrop()
                content(layout: layout, size: proxy.size)
                    .padding(layout.margin)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .environment(\.kgLayout, layout)
        }
        .environment(\.kgWorld, .meadow)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("name.screen")
        .onDisappear { speaking?.cancel() }
    }

    @ViewBuilder
    private func content(layout: KGLayout, size: CGSize) -> some View {
        if layout.isWide {
            HStack(spacing: layout.margin) {
                header(dogHeight: min(size.height * 0.5, 260))
                    .frame(maxWidth: size.width * 0.34)
                chooser(layout: layout)
            }
        } else {
            VStack(spacing: layout.spacing) {
                header(dogHeight: min(size.height * 0.2, 200))
                chooser(layout: layout)
            }
        }
    }

    private func header(dogHeight: CGFloat) -> some View {
        VStack(spacing: 8) {
            PosedCharacterView(character: .dog)
                .frame(height: dogHeight)
                .accessibilityHidden(true)
            Text("name.title")
                .font(.kgTitle)
                .foregroundStyle(Color.kgText)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The names scroll; the custom field and «Готово» stay pinned below so Done is always reachable.
    /// «Готово» appears only once the choice is valid: a dimmed disabled button fails the contrast audit.
    private func chooser(layout: KGLayout) -> some View {
        VStack(spacing: layout.spacing) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: layout.spacing)], spacing: layout.spacing) {
                    ForEach(CompanionName.famous.indices, id: \.self) { index in
                        nameButton(CompanionName.famous[index], selected: selection == .famous(index)) {
                            select(.famous(index))
                        }
                        .accessibilityIdentifier("name.option.\(index)")
                    }
                    customButton
                }
                .padding(.bottom, layout.lipDepth)
            }
            if selection == .custom { customField }
            if chosenName != nil { doneButton }
        }
    }

    private func nameButton(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark.circle.fill") }
                Text(verbatim: name).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.kgChunky(selected ? .sun : .sky))
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var customButton: some View {
        Button {
            select(.custom)
            fieldFocused = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selection == .custom ? "checkmark.circle.fill" : "pencil")
                Text("name.custom").multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.kgChunky(selection == .custom ? .sun : .pink))
        .accessibilityAddTraits(selection == .custom ? .isSelected : [])
        .accessibilityIdentifier("name.custom")
    }

    private var customField: some View {
        VStack(spacing: 4) {
            TextField(text: $customName) { Text("name.custom.placeholder") }
                .focused($fieldFocused)
                .font(.kgBody)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(.horizontal, 16)
                .frame(minHeight: DesignMetrics.gameTouchTarget)
                .background(Color.white, in: RoundedRectangle(cornerRadius: DesignMetrics.cornerRadius, style: .continuous))
                .accessibilityIdentifier("name.field")
            Text("name.custom.hint")
                .font(.footnote)
                .foregroundStyle(Color.kgText.opacity(0.7))
        }
    }

    private var doneButton: some View {
        Button {
            if let name = chosenName, services.companionName.choose(name) { speaking?.cancel() }
        } label: {
            Text("name.done").frame(maxWidth: .infinity)
        }
        .buttonStyle(.kgChunky(.mint))
        .accessibilityIdentifier("name.done")
    }

    /// The valid name the parent has picked or typed, if any.
    private var chosenName: String? {
        switch selection {
        case .famous(let index): CompanionName.famous[index]
        case .custom: CompanionName.normalized(customName)
        case nil: nil
        }
    }

    private func select(_ choice: Selection) {
        selection = choice
        guard case .famous(let index) = choice else { return }
        speaking?.cancel()
        let line = Speakable.line(id: "companion-name", VoiceText(text: CompanionName.famous[index], syllables: []))
        speaking = Task {
            for await _ in services.voice.speak(line) {}
        }
    }
}

#Preview {
    CompanionNamePickerView()
        .environment(PreviewSupport.services())
}
