//
//  ParentControlsView+Debug.swift
//  KidsGamesApp
//
//  DEBUG-only entry link in ParentControlsView and dedicated DebugSettingsView (KG-096, KG-169).
//  The entire file is compiled out of Release/App Store builds via #if DEBUG.
//

#if DEBUG
import SwiftUI

extension ParentControlsView {
    var debugSection: some View {
        Section {
            NavigationLink {
                DebugSettingsView()
            } label: {
                Label {
                    Text(verbatim: "Debug settings")
                } icon: {
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .foregroundStyle(Color.kgPrimary)
                }
            }
            .accessibilityIdentifier("parent.debug.open")
        } header: {
            Text(verbatim: "Debug (DEBUG only)")
        }
    }
}

struct DebugSettingsView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        @Bindable var subscription = services.subscription
        List {
            Section {
                Picker(selection: $subscription.simulation) {
                    Text(verbatim: "Store default").tag(PaymentSimulation.real)
                    Text(verbatim: "Subscribed").tag(PaymentSimulation.subscribed)
                    Text(verbatim: "Free").tag(PaymentSimulation.free)
                } label: {
                    Text(verbatim: "Payment")
                }
                .accessibilityIdentifier("debug.paymentSimulation")
            } header: {
                Text(verbatim: "Billing")
            } footer: {
                Text(verbatim: "Debug build only. Not included in App Store builds.")
            }
        }
        .navigationTitle(Text(verbatim: "Debug settings"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { DebugSettingsView() }
        .environment(PreviewSupport.services())
}
#endif
