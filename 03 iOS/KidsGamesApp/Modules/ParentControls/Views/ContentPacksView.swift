//
//  ContentPacksView.swift
//  KidsGamesApp
//
//  Parent-only Find a Pair content pack catalog (KG-121). Reached only through
//  ParentControlsView (behind PINGateView). Premium packs reuse the existing
//  gated SubscriptionPromptView paywall; no per-pack purchases exist (PD-03).
//

import SwiftUI

struct ContentPacksView: View {
    @Environment(AppServices.self) private var services
    var onOpenPaywall: () -> Void = {}

    private var languageCode: String {
        services.localization.currentLanguage.rawValue
    }

    var body: some View {
        let sections = services.contentPacks.catalogSections()
        List {
            ForEach(Array(sections.enumerated()), id: \.element.section.id) { index, group in
                Section {
                    ForEach(group.packs) { pack in
                        packRow(pack)
                    }
                } header: {
                    Text(sectionTitleKey(for: group.section))
                } footer: {
                    if index == sections.count - 1 {
                        Text("parent.packs.footer")
                    }
                }
            }
        }
        .navigationTitle(Text("parent.packs.title"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await services.contentPacks.refreshCatalog()
        }
        .task {
            await services.contentPacks.loadCached()
            await services.contentPacks.refreshCatalog()
        }
    }

    private func packRow(_ pack: ContentPackSummary) -> some View {
        let installed = services.contentPacks.isInstalled(pack.id)
        let isDownloading = services.contentPacks.downloadingPackIDs.contains(pack.id)
        let error = services.contentPacks.errorsByPackID[pack.id]

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: pack.localizedTitle(for: languageCode))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.kgText)
                    metadataSubtitle(for: pack)
                        .font(.footnote)
                        .foregroundStyle(Color.kgText.opacity(0.7))
                }
                Spacer()
                packAction(for: pack, installed: installed, isDownloading: isDownloading)
            }

            if error != nil {
                Label("parent.packs.downloadFailed", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.kgError)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("parent.pack.\(pack.id)")
    }

    @ViewBuilder
    private func packAction(for pack: ContentPackSummary, installed: Bool, isDownloading: Bool) -> some View {
        if installed {
            Toggle(
                "",
                isOn: Binding(
                    get: { services.contentPacks.isEnabled(pack.id) },
                    set: { services.contentPacks.setEnabled($0, for: pack.id) }
                )
            )
            .labelsHidden()
            .disabled(services.contentPacks.isEnabled(pack.id) && !services.contentPacks.canDisable(pack.id))
            .accessibilityLabel(Text(verbatim: pack.localizedTitle(for: languageCode)))
            .accessibilityIdentifier("parent.pack.\(pack.id).toggle")
        } else if isDownloading {
            ProgressView()
                .accessibilityIdentifier("parent.pack.\(pack.id).loading")
        } else if pack.tier == .premium
            && !services.contentPacks.isSeasonallyFree(pack)
            && !services.contentPacks.isSubscribed {
            Button("parent.packs.includedWithSubscription") {
                onOpenPaywall()
            }
            .buttonStyle(.bordered)
            .font(.footnote.weight(.semibold))
            .accessibilityIdentifier("parent.pack.\(pack.id).subscribe")
        } else if !services.contentPacks.isUnlocked(pack) {
            if let required = pack.unlock.requiredLevels {
                Text("parent.packs.progress \(services.contentPacks.completedFindAPairLevels) \(required)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.kgText.opacity(0.75))
                    .accessibilityIdentifier("parent.pack.\(pack.id).locked")
            }
        } else {
            Button("parent.packs.download") {
                Task { _ = await services.contentPacks.download(pack) }
            }
            .buttonStyle(.borderedProminent)
            .font(.footnote.weight(.semibold))
            .accessibilityIdentifier("parent.pack.\(pack.id).download")
        }
    }

    @ViewBuilder
    private func metadataSubtitle(for pack: ContentPackSummary) -> some View {
        if pack.isBundled {
            Text("parent.packs.bundled")
        } else if let window = pack.freeWindow, services.contentPacks.isSeasonallyFree(pack) {
            Text("parent.packs.freeUntil \(window.end.formatted(date: .abbreviated, time: .omitted))")
        } else {
            Text(verbatim: ContentPackService.formattedSize(pack.sizeBytes))
        }
    }

    private func sectionTitleKey(for section: ContentPackCatalogSection) -> LocalizedStringKey {
        switch section {
        case .seasonalFree: "parent.packs.section.seasonal"
        case .starterAndFree: "parent.packs.section.free"
        case .subscription: "parent.packs.section.subscription"
        }
    }
}
