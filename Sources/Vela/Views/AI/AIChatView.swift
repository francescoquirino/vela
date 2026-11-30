import SwiftUI
import AppKit

struct AIChatView: View {
    @Environment(AIStore.self) private var ai
    @Environment(PortfolioStore.self) private var store
    @State private var draft = ""
    @State private var showPicker = false
    @FocusState private var inputFocused: Bool

    private var provider: AIProvider { ai.provider ?? .anthropic }
    private var modelName: String { ai.currentModel?.name ?? "the model" }
    private var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !ai.isStreaming }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 24) {
                        if ai.messages.isEmpty {
                            EmptyChatView(
                                provider: provider,
                                modelName: modelName,
                                shares: ai.settings.sharePortfolio,
                                onPick: { send($0) }
                            )
                        }
                        ForEach(ai.messages) { message in
                            MessageView(message: message, provider: provider) {
                                ai.retryLast(portfolio: store)
                            }
                            .id(message.id)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 24)
                    .frame(maxWidth: 860)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: ai.messages.last?.text) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
                .onChange(of: ai.messages.count) {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
            inputBar
        }
        .onAppear {
            inputFocused = true
            if ai.models.isEmpty { Task { await ai.refreshModels() } }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { ai.newChat() } label: {
                    Label("New chat", systemImage: "square.and.pencil")
                }
                .disabled(ai.messages.isEmpty)
                .help("New chat")
                Button { ai.showSettings = true } label: {
                    Label("AI settings", systemImage: "slider.horizontal.3")
                }
                .help("AI settings")
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Spacer()
            Button { showPicker.toggle() } label: {
                HStack(spacing: 9) {
                    ProviderBadge(provider: provider, size: 22)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(modelName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(provider.name).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 6)
                .padding(.trailing, 12)
                .padding(.vertical, 5)
                .background(Color.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Choose a model")
            .popover(isPresented: $showPicker, arrowEdge: .bottom) {
                ModelPicker(onDone: { showPicker = false })
                    .environment(ai)
            }

            Button { ai.showSettings = true } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ai.settings.sharePortfolio ? Color.gain : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                    Text(ai.settings.sharePortfolio ? "Can see your portfolio" : "Can't see your portfolio")
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Change what the AI can see")
            Spacer()
        }
        .padding(.vertical, 12)
    }

    // MARK: Composer

    private var inputBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Message \(modelName)…", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .lineLimit(1...8)
                    .focused($inputFocused)
                    .onSubmit { send(draft) }
                    .padding(.vertical, 7)
                Button {
                    if ai.isStreaming { ai.stop() } else { send(draft) }
                } label: {
                    Image(systemName: ai.isStreaming ? "stop.fill" : "arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(canSend || ai.isStreaming ? Color.accentColor : Color.secondary.opacity(0.35), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend && !ai.isStreaming)
                .help(ai.isStreaming ? "Stop responding" : "Send")
            }
            .padding(.leading, 18)
            .padding(.trailing, 7)
            .padding(.vertical, 7)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 23, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(inputFocused ? Color.accentColor.opacity(0.5) : Color.hairline))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)

            Text("AI can make mistakes and is not a substitute for a financial advisor.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 32)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(maxWidth: 860)
        .frame(maxWidth: .infinity)
    }

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ai.isStreaming else { return }
        ai.send(trimmed, portfolio: store)
        draft = ""
    }
}

// MARK: - Messages

struct MessageView: View {
    let message: ChatMessage
    let provider: AIProvider
    let onRetry: () -> Void
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 90)
                Text(message.text)
                    .font(.system(size: 14.5))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        } else {
            HStack(alignment: .top, spacing: 14) {
                ProviderBadge(provider: provider, size: 30)
                VStack(alignment: .leading, spacing: 10) {
                    if message.thinking {
                        ThinkingLabel()
                    } else if message.text.isEmpty && message.streaming {
                        TypingDots()
                    }
                    if !message.text.isEmpty {
                        MarkdownText(source: message.text)
                    }
                    if let error = message.error {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(error).font(.callout).fixedSize(horizontal: false, vertical: true)
                                Button("Try again", action: onRetry).controlSize(.small)
                            }
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    if let note = message.note {
                        Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                    }
                    if !message.streaming && !message.text.isEmpty {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(message.text, forType: .string)
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .opacity(hovering || copied ? 1 : 0)
                    }
                }
                .padding(.top, 4)
                Spacer(minLength: 40)
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
        }
    }
}

// MARK: - Empty chat

struct EmptyChatView: View {
    let provider: AIProvider
    let modelName: String
    let shares: Bool
    let onPick: (String) -> Void

    private var suggestions: [(icon: String, text: String)] {
        shares ? [
            ("chart.line.uptrend.xyaxis", "How is my portfolio doing?"),
            ("scalemass", "Which holding weighs the most, and why does it matter?"),
            ("sun.max", "Explain what happened to my holdings today"),
            ("dollarsign.arrow.circlepath", "How exposed am I to the US dollar?"),
            ("trophy", "Which are my best and worst holdings?"),
            ("graduationcap", "Explain my return like I'm a beginner"),
        ] : [
            ("graduationcap", "What is an ETF and how does it work?"),
            ("percent", "What's the difference between gain and return?"),
            ("dollarsign.arrow.circlepath", "What is currency risk?"),
            ("square.grid.2x2", "Why do people say to diversify?"),
            ("function", "How is the average cost per share calculated?"),
            ("calendar", "What does “previous close” mean?"),
        ]
    }

    var body: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle().fill(provider.tint.opacity(0.14)).frame(width: 96, height: 96)
                ProviderBadge(provider: provider, size: 60)
            }
            VStack(spacing: 8) {
                Text("Hi, I'm your assistant").font(.system(size: 28, weight: .bold)).tracking(-0.5)
                Text(shares
                     ? "I'm running on \(modelName) and I can see your portfolio. Ask me anything."
                     : "I'm running on \(modelName). I can't see your portfolio; you can turn that on in settings.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(suggestions, id: \.text) { s in
                    SuggestionCard(icon: s.icon, text: s.text) { onPick(s.text) }
                }
            }
        }
        .padding(.top, 36)
        .padding(.bottom, 12)
    }
}

private struct SuggestionCard: View {
    let icon: String
    let text: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 30, height: 30)
                    .background(Color.accentColor.opacity(0.11), in: Circle())
                Text(text)
                    .font(.system(size: 13.5, weight: .medium))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Color.surfaceHover : Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
