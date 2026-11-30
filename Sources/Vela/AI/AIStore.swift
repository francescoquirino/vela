import SwiftUI
import Observation

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
    var thinking = false
    var streaming = false
    var error: String? = nil
    var note: String? = nil
}

/// Connection to the chosen AI, consent, instructions and the conversation.
@MainActor
@Observable
final class AIStore {
    struct Settings: Codable {
        var provider: AIProvider?
        var addresses: [String: String] = [:]
        var modelID: String?
        var modelName: String?
        var models: [AIModel] = []
        /// Consent is per service: switching service asks again.
        var consentProvider: AIProvider?
        var useInstructions = true
        var sharePortfolio = false
        var customInstructions = ""
        var effort: AIEffort = .medium
    }

    private(set) var settings: Settings
    private(set) var connecting = false
    private(set) var connectError: String?
    private(set) var loadingModels = false
    private(set) var modelsError: String?
    private(set) var messages: [ChatMessage] = []
    private(set) var isStreaming = false
    var showSettings = false
    var showConnect = false

    @ObservationIgnored private var keys: [AIProvider: String] = [:]
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored private var frozenSystem: String?

    private static var fileURL: URL { Storage.folder.appendingPathComponent("ai.json") }

    init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = saved
        } else {
            settings = Settings()
        }
    }

    // MARK: State

    var provider: AIProvider? { settings.provider }
    var models: [AIModel] { settings.models }
    var isConnected: Bool { settings.provider != nil && settings.modelID != nil }
    var needsConsent: Bool { isConnected && settings.consentProvider != settings.provider }

    var currentModel: AIModel? {
        guard let id = settings.modelID else { return nil }
        return settings.models.first { $0.id == id } ?? AIModel(id: id, name: settings.modelName ?? id)
    }

    var supportsEffort: Bool { currentModel.map { AIEffort.isSupported(by: $0.id) } ?? false }

    func address(for provider: AIProvider) -> String {
        settings.addresses[provider.rawValue] ?? provider.defaultBaseURL
    }

    func hasSavedKey(_ provider: AIProvider) -> Bool {
        if keys[provider] != nil { return true }
        if let key = AIKeychain.load(provider) {
            keys[provider] = key
            return true
        }
        return false
    }

    private func key(for provider: AIProvider) -> String? {
        if let k = keys[provider] { return k }
        let k = AIKeychain.load(provider)
        keys[provider] = k
        return k
    }

    private func connection(for provider: AIProvider) throws -> AIConnection {
        guard let url = URL(string: address(for: provider).trimmingCharacters(in: .whitespacesAndNewlines)), url.host != nil else {
            throw AIError.badURL
        }
        let key = key(for: provider)
        if provider.needsKey && (key ?? "").isEmpty { throw AIError.missingKey }
        return AIConnection(provider: provider, baseURL: url, apiKey: key)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Connection

    /// Validates the key by fetching the model list; on success, saves it to the Keychain.
    @discardableResult
    func connect(_ provider: AIProvider, key typed: String, address: String) async -> Bool {
        connecting = true
        connectError = nil
        defer { connecting = false }

        let trimmedKey = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmedKey.isEmpty ? self.key(for: provider) : trimmedKey
        if provider.needsKey && (key ?? "").isEmpty {
            connectError = "Paste your \(provider.name) API key."
            return false
        }
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedAddress), url.host != nil else {
            connectError = AIError.badURL.errorDescription
            return false
        }

        do {
            let list = try await AIClient.listModels(AIConnection(provider: provider, baseURL: url, apiKey: key))
            if let key, !key.isEmpty, !trimmedKey.isEmpty {
                AIKeychain.save(key, for: provider)
            }
            keys[provider] = key
            settings.addresses[provider.rawValue] = trimmedAddress
            settings.provider = provider
            settings.models = list
            let model = provider.defaultModel(in: list)
            settings.modelID = model?.id
            settings.modelName = model?.name
            showConnect = false
            save()
            newChat()
            return true
        } catch {
            connectError = describe(error)
            return false
        }
    }

    func refreshModels() async {
        guard let provider = settings.provider, !loadingModels else { return }
        loadingModels = true
        modelsError = nil
        defer { loadingModels = false }
        do {
            let list = try await AIClient.listModels(try connection(for: provider))
            settings.models = list
            if let id = settings.modelID, !list.contains(where: { $0.id == id }), let fallback = provider.defaultModel(in: list) {
                settings.modelID = fallback.id
                settings.modelName = fallback.name
            }
            save()
        } catch {
            modelsError = describe(error)
        }
    }

    func select(_ model: AIModel) {
        guard model.id != settings.modelID else { return }
        settings.modelID = model.id
        settings.modelName = model.name
        save()
    }

    /// Disconnects the current service and deletes its key from the Keychain.
    func disconnect() {
        guard let provider = settings.provider else { return }
        stop()
        AIKeychain.delete(provider)
        keys[provider] = nil
        settings.provider = nil
        settings.modelID = nil
        settings.modelName = nil
        settings.models = []
        settings.consentProvider = nil
        messages = []
        frozenSystem = nil
        save()
    }

    // MARK: Consent and instructions

    func giveConsent(useInstructions: Bool, sharePortfolio: Bool, customInstructions: String) {
        settings.useInstructions = useInstructions
        settings.sharePortfolio = sharePortfolio
        settings.customInstructions = customInstructions
        settings.consentProvider = settings.provider
        frozenSystem = nil
        save()
    }

    func setUseInstructions(_ value: Bool) { settings.useInstructions = value; frozenSystem = nil; save() }
    func setSharePortfolio(_ value: Bool) { settings.sharePortfolio = value; frozenSystem = nil; save() }
    func setCustomInstructions(_ value: String) { settings.customInstructions = value; frozenSystem = nil; save() }
    func setEffort(_ value: AIEffort) { settings.effort = value; save() }

    func systemPreview(portfolio: PortfolioStore) -> String {
        AIPrompt.system(
            useInstructions: settings.useInstructions,
            sharePortfolio: settings.sharePortfolio,
            customInstructions: settings.customInstructions,
            portfolio: portfolio
        )
    }

    // MARK: Chat

    func newChat() {
        stop()
        messages = []
        frozenSystem = nil
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
        if let i = messages.lastIndex(where: { $0.streaming }) {
            messages[i].streaming = false
            messages[i].thinking = false
            if messages[i].text.isEmpty && messages[i].error == nil { messages[i].note = "Response stopped." }
        }
        isStreaming = false
    }

    func retryLast(portfolio: PortfolioStore) {
        guard let lastUser = messages.last(where: { $0.role == .user })?.text else { return }
        if let i = messages.lastIndex(where: { $0.role == .assistant }), messages[i].error != nil {
            messages.remove(at: i)
        }
        if let i = messages.lastIndex(where: { $0.role == .user }) { messages.remove(at: i) }
        send(lastUser, portfolio: portfolio)
    }

    func send(_ raw: String, portfolio: PortfolioStore) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming, let provider = settings.provider, let model = currentModel else { return }

        // Instructions stay identical for the whole chat so the service can reuse its cache.
        if frozenSystem == nil { frozenSystem = systemPreview(portfolio: portfolio) }
        let system = frozenSystem ?? ""

        messages.append(ChatMessage(role: .user, text: text))
        let history = messages
            .filter { $0.error == nil && !$0.text.isEmpty }
            .map { ChatTurn(role: $0.role == .user ? .user : .assistant, text: $0.text) }
        let reply = ChatMessage(role: .assistant, text: "", streaming: true)
        messages.append(reply)
        let replyID = reply.id
        isStreaming = true

        let conn: AIConnection
        do { conn = try connection(for: provider) } catch {
            fail(replyID, error)
            return
        }
        let effort = settings.effort

        streamTask = Task { [weak self] in
            do {
                for try await event in AIClient.stream(conn, model: model, system: system, history: history, effort: effort) {
                    self?.apply(event, to: replyID)
                }
            } catch is CancellationError {
            } catch {
                self?.fail(replyID, error)
            }
            self?.finish(replyID)
        }
    }

    private func index(_ id: UUID) -> Int? { messages.firstIndex { $0.id == id } }

    private func apply(_ event: AIStreamEvent, to id: UUID) {
        guard let i = index(id) else { return }
        switch event {
        case .text(let chunk):
            messages[i].thinking = false
            messages[i].text += chunk
        case .thinking:
            if messages[i].text.isEmpty { messages[i].thinking = true }
        case .stop(let reason):
            switch reason {
            case "refusal": messages[i].note = "The model declined to answer this request."
            case "max_tokens", "length": messages[i].note = "Response cut off: the length limit was reached."
            default: break
            }
        case .done:
            break
        }
    }

    private func fail(_ id: UUID, _ error: Error) {
        guard let i = index(id) else { return }
        messages[i].error = describe(error)
        messages[i].streaming = false
        messages[i].thinking = false
        isStreaming = false
    }

    private func finish(_ id: UUID) {
        if let i = index(id) {
            messages[i].streaming = false
            messages[i].thinking = false
            if messages[i].text.isEmpty && messages[i].error == nil && messages[i].note == nil {
                messages[i].note = "No response from the model."
            }
        }
        isStreaming = false
        streamTask = nil
    }

    private func describe(_ error: Error) -> String {
        if let e = error as? AIError { return e.errorDescription ?? "Unknown error." }
        if error is DecodingError { return "The service replied in an unexpected format. Check the address." }
        return error.localizedDescription
    }
}
