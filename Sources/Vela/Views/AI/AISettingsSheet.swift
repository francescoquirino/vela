import SwiftUI

struct AISettingsSheet: View {
    @Environment(AIStore.self) private var ai
    @Environment(PortfolioStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""
    @State private var showPreview = false
    @State private var confirmDisconnect = false

    var body: some View {
        let provider = ai.provider ?? .anthropic

        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("AI settings").font(.system(size: 22, weight: .semibold))
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }

            group("Connected service") {
                HStack(spacing: 12) {
                    ProviderBadge(provider: provider, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name).fontWeight(.semibold)
                        Text("\(ai.currentModel?.name ?? "—") · \(provider.company)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Change") {
                        ai.showConnect = true
                        dismiss()
                    }
                    Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                }
                .padding(14)
            }

            group("What the AI can see") {
                VStack(spacing: 0) {
                    toggleRow(
                        "Vela's instructions",
                        "Portfolio assistant role, replies in your language, no buy or sell advice.",
                        Binding(get: { ai.settings.useInstructions }, set: { ai.setUseInstructions($0) })
                    )
                    Divider().padding(.leading, 14)
                    toggleRow(
                        "Portfolio data",
                        "Holdings, quantities, prices, gains and watchlist. No personal data.",
                        Binding(get: { ai.settings.sharePortfolio }, set: { ai.setSharePortfolio($0) })
                    )
                }
            }

            group("Custom instructions") {
                TextEditor(text: $custom)
                    .font(.system(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 70)
                    .onChange(of: custom) { ai.setCustomInstructions(custom) }
            }

            if ai.supportsEffort {
                group("\(provider.name) reasoning") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Reasoning", selection: Binding(get: { ai.settings.effort }, set: { ai.setEffort($0) })) {
                            ForEach(AIEffort.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        Text("More reasoning means more careful answers, but slower and more expensive ones.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                }
            }

            DisclosureGroup(isExpanded: $showPreview) {
                ScrollView {
                    let preview = ai.systemPreview(portfolio: store)
                    Text(preview.isEmpty ? "No instructions: the AI only receives your messages." : preview)
                        .font(.system(size: 11.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(height: 170)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.top, 8)
            } label: {
                Label("See what the AI receives", systemImage: "eye").font(.callout.weight(.medium))
            }

            Text("Changes apply from your next message.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(26)
        .frame(width: 580)
        .onAppear { custom = ai.settings.customInstructions }
        .confirmationDialog("Disconnect \(provider.name)?", isPresented: $confirmDisconnect) {
            Button("Disconnect", role: .destructive) {
                ai.disconnect()
                dismiss()
            }
        } message: {
            Text("The key will be deleted from your Mac's Keychain and the chat will be closed.")
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            content()
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))
        }
    }

    private func toggleRow(_ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: binding).toggleStyle(.switch).labelsHidden()
        }
        .padding(14)
    }
}
