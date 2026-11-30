import SwiftUI

/// AI Assistant section: connect → consent → chat.
struct AIView: View {
    @Environment(AIStore.self) private var ai
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        @Bindable var ai = ai

        Group {
            if !ai.isConnected || ai.showConnect {
                AIConnectView()
            } else if ai.needsConsent {
                AIConsentView()
            } else {
                AIChatView()
            }
        }
        .navigationTitle("AI Assistant")
        .sheet(isPresented: $ai.showSettings) {
            AISettingsSheet()
                .environment(ai)
                .environment(store)
        }
    }
}

// MARK: - Connect

struct AIConnectView: View {
    @Environment(AIStore.self) private var ai
    @State private var selected: AIProvider = .anthropic
    @State private var key = ""
    @State private var address = ""
    @State private var savedKey = false

    var body: some View {
        PageScroll {
            HStack(alignment: .top) {
                SectionTitle(
                    title: "Connect your AI",
                    subtitle: "Use your own account. Your key stays in your Mac's Keychain, and messages go straight to the service you choose."
                )
                Spacer()
                if ai.isConnected {
                    Button("Cancel") { ai.showConnect = false }
                        .controlSize(.large)
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                ForEach(AIProvider.allCases) { provider in
                    ProviderCard(
                        provider: provider,
                        selected: provider == selected,
                        connected: ai.provider == provider
                    ) { select(provider) }
                }
            }

            connectCard
        }
        .onAppear { select(ai.provider ?? .anthropic, animated: false) }
    }

    private func select(_ provider: AIProvider, animated: Bool = true) {
        if animated {
            withAnimation(.snappy) { selected = provider }
        } else {
            selected = provider
        }
        key = ""
        address = ai.address(for: provider)
        savedKey = provider.acceptsKey && ai.hasSavedKey(provider)
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                ProviderBadge(provider: selected, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Connect \(selected.name)").font(.system(size: 20, weight: .semibold))
                    Text("\(selected.company) · \(selected.tagline)").foregroundStyle(.secondary)
                }
                Spacer()
            }

            if selected.acceptsKey {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(selected.needsKey ? "API key" : "API key (optional)").fontWeight(.medium)
                        Spacer()
                        if let page = selected.keyPage {
                            Link(destination: page) {
                                Label("Get a key", systemImage: "arrow.up.right")
                            }
                            .font(.callout)
                        }
                    }
                    SecureField(savedKey ? "Key already saved: leave empty to keep using it" : selected.keyHint, text: $key)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .onSubmit(connect)
                    Label("Stays in your Mac's Keychain. Vela only uses it to talk to \(selected.company).", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if selected.editableAddress {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Server address").fontWeight(.medium)
                    TextField(selected.defaultBaseURL, text: $address)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .font(.system(.body, design: .monospaced))
                        .onSubmit(connect)
                    if let tip = selected.localTip {
                        Label(tip, systemImage: "lightbulb")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if selected.isLocal, let page = selected.keyPage {
                        Link(destination: page) {
                            Label("Download \(selected.name)", systemImage: "arrow.down.circle")
                        }
                        .font(.callout)
                    }
                }
            }

            if let error = ai.connectError {
                NoticeBanner(text: error)
            }

            HStack {
                Spacer()
                Button(action: connect) {
                    HStack(spacing: 8) {
                        if ai.connecting { ProgressView().controlSize(.small) }
                        Text(ai.connecting ? "Connecting…" : "Connect \(selected.name)")
                    }
                    .frame(minWidth: 150)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(ai.connecting)
                .keyboardShortcut(.defaultAction)
            }
        }
        .card(padding: 24)
        .animation(.snappy, value: selected)
    }

    private func connect() {
        let target = selected
        let addr = target.editableAddress ? address : target.defaultBaseURL
        Task { await ai.connect(target, key: key, address: addr) }
    }
}

private struct ProviderCard: View {
    let provider: AIProvider
    let selected: Bool
    let connected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ProviderBadge(provider: provider, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(provider.name).font(.system(size: 14, weight: .semibold))
                        if connected {
                            Circle().fill(Color.gain).frame(width: 6, height: 6)
                        }
                    }
                    Text(provider.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .background(hovering && !selected ? Color.surfaceHover : Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.hairline, lineWidth: selected ? 2 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Consent

struct AIConsentView: View {
    @Environment(AIStore.self) private var ai
    @Environment(PortfolioStore.self) private var store
    @State private var useInstructions = true
    @State private var sharePortfolio = false
    @State private var custom = ""
    @State private var showPreview = false

    var body: some View {
        let provider = ai.provider ?? .anthropic
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    ZStack(alignment: .bottomTrailing) {
                        ProviderBadge(provider: provider, size: 64)
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Color.accentColor, in: Circle())
                            .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 3))
                            .offset(x: 4, y: 4)
                    }
                    Text("Before you start").font(.system(size: 30, weight: .bold)).tracking(-0.5)
                    Text(provider.isLocal
                         ? "\(provider.name) runs on your Mac, so your messages never leave your computer. You still decide what it can see."
                         : "When you message the assistant, Vela sends your messages to \(provider.name) (\(provider.company)). You decide what it can see.")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 12) {
                    ConsentRow(
                        icon: "text.badge.checkmark",
                        title: "Give the AI Vela's instructions",
                        text: "Tells it that it's your portfolio assistant: clear answers in your language, with no advice on what to buy or sell.",
                        isOn: $useInstructions
                    )
                    ConsentRow(
                        icon: "chart.pie.fill",
                        title: "Share your portfolio data",
                        text: "Holdings, quantities, prices, gains and your watchlist. No personal data. Without this, the AI doesn't know your numbers.",
                        isOn: $sharePortfolio
                    )
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Custom instructions").fontWeight(.semibold)
                    Text("Optional. For example: “I'm a beginner, explain technical terms.”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $custom)
                        .font(.system(size: 14))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 76)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.hairline))
                }
                .card(padding: 18)

                DisclosureGroup(isExpanded: $showPreview) {
                    let preview = AIPrompt.system(useInstructions: useInstructions, sharePortfolio: sharePortfolio, customInstructions: custom, portfolio: store)
                    ScrollView {
                        Text(preview.isEmpty ? "No instructions: the AI will only receive your messages." : preview)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .frame(height: 200)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.top, 8)
                } label: {
                    Label("See exactly what the AI will receive", systemImage: "eye")
                        .font(.callout.weight(.medium))
                }

                HStack(spacing: 12) {
                    Button("Change service") { ai.showConnect = true }
                        .controlSize(.large)
                    Spacer()
                    Button {
                        ai.giveConsent(useInstructions: useInstructions, sharePortfolio: sharePortfolio, customInstructions: custom)
                    } label: {
                        Text("Start chatting").frame(minWidth: 150)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 40)
            .frame(maxWidth: 660)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            useInstructions = ai.settings.useInstructions
            sharePortfolio = ai.settings.sharePortfolio
            custom = ai.settings.customInstructions
        }
    }
}

struct ConsentRow: View {
    let icon: String
    let title: String
    let text: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .card(padding: 16)
    }
}
