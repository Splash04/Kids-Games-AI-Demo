//
//  CompanionNameEditView.swift
//  KidsGamesApp
//
//  Parent controls: rename the companion dog (KG-089). The same names as the first-launch picker with
//  a checkmark on the current one, a field for a typed name and «Сохранить». Silent: no voice here.
//

import SwiftUI

struct CompanionNameEditView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var selected: String
    @State private var customName = ""

    init(currentName: String = "") {
        _selected = State(initialValue: currentName)
    }

    var body: some View {
        List {
            Section {
                ForEach(CompanionName.famous(in: locale), id: \.self) { name in
                    Button {
                        selected = name
                        customName = ""
                    } label: {
                        HStack {
                            Text(verbatim: name).foregroundStyle(Color.kgText)
                            Spacer()
                            if name == selected && customName.isEmpty {
                                Image(systemName: "checkmark").foregroundStyle(Color.kgPrimary)
                            }
                        }
                        .frame(minHeight: DesignMetrics.minTouchTarget)
                    }
                    .accessibilityAddTraits(name == selected && customName.isEmpty ? .isSelected : [])
                }
            }

            Section {
                TextField(text: $customName) { Text("name.custom.placeholder") }
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .frame(minHeight: DesignMetrics.minTouchTarget)
            } header: {
                Text("name.custom")
            } footer: {
                Text("name.custom.hint")
            }

            Section {
                Button {
                    // A failed save keeps the screen open so the parent can try again.
                    if services.companionName.choose(chosenName ?? "") { dismiss() }
                } label: {
                    Text("parent.companion.name.save")
                        .frame(maxWidth: .infinity, minHeight: DesignMetrics.minTouchTarget)
                }
                .disabled(chosenName == nil)
            }
        }
        .navigationTitle(Text("parent.companion.name"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A typed name wins over a list pick; nil while it is invalid.
    private var chosenName: String? {
        customName.isEmpty ? CompanionName.normalized(selected) : CompanionName.normalized(customName)
    }
}

#Preview {
    NavigationStack { CompanionNameEditView(currentName: "Buddy") }
        .environment(PreviewSupport.services())
}
