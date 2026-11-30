import SwiftUI

/// Model menu for the connected service: recommended first, search, reasoning level.
struct ModelPicker: View {
    @Environment(AIStore.self) private var ai
    let onDone: () -> Void
    @State private var query = ""

    private var provider: AIProvider { ai.provider ?? .anthropic }

    private var filtered: [AIModel] {
        guard !query.isEmpty else { return ai.models }
        return ai.models.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    private var recommended: [AIModel] {
        guard query.isEmpty else { return [] }
        return provider.preferredIDs.compactMap { id in ai.models.first { $0.id == id } }
    }

    private var others: [AIModel] {
        let rec = Set(recommended.map(\.id))
        return filtered.filter { !rec.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ProviderBadge(provider: provider, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(provider.name).font(.system(size: 15, weight: .semibold))
                    Text("\(provider.company) · \(ai.models.count) models").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Change service") {
                    onDone()
                    ai.showConnect = true
                }
                .controlSize(.small)
            }
            .padding(14)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search models", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.hairline))
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !recommended.isEmpty {
                        sectionLabel("Recommended")
                        ForEach(recommended) { row($0) }
                        if !others.isEmpty { sectionLabel("All models") }
                    }
                    ForEach(others) { row($0) }
                    if filtered.isEmpty {
                        Text(ai.loadingModels ? "Loading models…" : "No models found.")
                            .foregroundStyle(.secondary)
                            .padding(20)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(8)
            }
            .frame(height: 340)

            if ai.supportsEffort {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Reasoning").font(.system(size: 12, weight: .semibold))
                        Spacer()
                        Text(effortHint).font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Reasoning", selection: Binding(get: { ai.settings.effort }, set: { ai.setEffort($0) })) {
                        ForEach(AIEffort.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .padding(14)
            }

            Divider()
            HStack {
                if ai.loadingModels {
                    ProgressView().controlSize(.mini)
                    Text("Refreshing the list…").font(.caption).foregroundStyle(.secondary)
                } else if let error = ai.modelsError {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption)
                    Text(error).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                } else {
                    Button {
                        Task { await ai.refreshModels() }
                    } label: {
                        Label("Refresh list", systemImage: "arrow.clockwise").font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 430)
        .task { if ai.models.isEmpty { await ai.refreshModels() } }
    }

    private var effortHint: String {
        switch ai.settings.effort {
        case .low: "Faster answers"
        case .medium: "A balance of speed and care"
        case .high: "More time, more accuracy"
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func row(_ model: AIModel) -> some View {
        ModelRow(model: model, provider: provider, selected: model.id == ai.settings.modelID) {
            ai.select(model)
            onDone()
        }
    }
}

private struct ModelRow: View {
    let model: AIModel
    let provider: AIProvider
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: selected ? 5 : 1.2)
                        .frame(width: 16, height: 16)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(model.name)
                            .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                        if let badge = provider.badge(for: model.id) {
                            BadgeChip(badge: badge)
                        }
                    }
                    let detail = [model.name == model.id ? nil : model.id, model.contextLabel].compactMap { $0 }
                    if !detail.isEmpty {
                        Text(detail.joined(separator: " · "))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.10) : (hovering ? Color.surfaceHover : Color.clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
