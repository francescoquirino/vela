import Foundation

struct AIConnection: Sendable {
    let provider: AIProvider
    let baseURL: URL
    let apiKey: String?
}

struct ChatTurn: Sendable {
    enum Role: String, Sendable { case user, assistant }
    let role: Role
    let text: String
}

/// Talks to AI services: Claude through Anthropic's Messages API, everyone else through Chat Completions.
enum AIClient {
    /// Anthropic API version sent in the `anthropic-version` header.
    static let anthropicVersion = "2026-10-21"

    /// Claude models for which we request the server-side fallback when a request is declined.
    private static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-mythos-5-2", "claude-mythos-5-1",
        "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 900
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    // MARK: - Models

    static func listModels(_ c: AIConnection) async throws -> [AIModel] {
        let models: [AIModel]
        switch c.provider.api {
        case .anthropic: models = try await anthropicModels(c)
        case .openAI: models = try await openAIModels(c)
        }
        let kept = models.filter { c.provider.keeps($0.id) }
        guard !kept.isEmpty else { throw AIError.noModels }
        return sortModels(kept, provider: c.provider)
    }

    private static func sortModels(_ models: [AIModel], provider: AIProvider) -> [AIModel] {
        let preferred = provider.preferredIDs
        return models.sorted { a, b in
            let ia = preferred.firstIndex(of: a.id) ?? Int.max
            let ib = preferred.firstIndex(of: b.id) ?? Int.max
            if ia != ib { return ia < ib }
            if let ca = a.created, let cb = b.created, ca != cb { return ca > cb }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    private static func anthropicModels(_ c: AIConnection) async throws -> [AIModel] {
        struct Page: Decodable {
            struct Item: Decodable {
                let id: String
                let display_name: String?
                let created_at: String?
                let max_input_tokens: Int?
                let max_tokens: Int?
            }
            let data: [Item]
            let has_more: Bool?
            let last_id: String?
        }
        let iso = ISO8601DateFormatter()
        var all: [AIModel] = []
        var after: String?
        for _ in 0..<10 {
            var comps = URLComponents(url: c.baseURL.appendingPathComponent("v1/models"), resolvingAgainstBaseURL: false)
            comps?.queryItems = [URLQueryItem(name: "limit", value: "100")] + (after.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
            guard let url = comps?.url else { throw AIError.badURL }
            var request = URLRequest(url: url)
            applyHeaders(&request, c)
            let data = try await send(request, provider: c.provider)
            let page = try JSONDecoder().decode(Page.self, from: data)
            all += page.data.map {
                AIModel(
                    id: $0.id,
                    name: $0.display_name ?? $0.id,
                    created: $0.created_at.flatMap { iso.date(from: $0) },
                    contextWindow: $0.max_input_tokens,
                    maxOutput: $0.max_tokens
                )
            }
            guard page.has_more == true, let last = page.last_id else { break }
            after = last
        }
        return all
    }

    private static func openAIModels(_ c: AIConnection) async throws -> [AIModel] {
        struct List: Decodable {
            struct Item: Decodable {
                let id: String
                let name: String?
                let created: Double?
                let context_length: Int?
            }
            let data: [Item]
        }
        var request = URLRequest(url: c.baseURL.appendingPathComponent("models"))
        applyHeaders(&request, c)
        let data = try await send(request, provider: c.provider)
        let list = try JSONDecoder().decode(List.self, from: data)
        return list.data.map { item in
            let id = item.id.hasPrefix("models/") ? String(item.id.dropFirst(7)) : item.id
            return AIModel(
                id: id,
                name: item.name ?? id,
                created: item.created.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil },
                contextWindow: item.context_length
            )
        }
    }

    // MARK: - Streaming chat

    static func stream(
        _ c: AIConnection,
        model: AIModel,
        system: String,
        history: [ChatTurn],
        effort: AIEffort
    ) -> AsyncThrowingStream<AIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try makeChatRequest(c, model: model, system: system, history: history, effort: effort)
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw AIError.service("Invalid response from the service.") }
                    if !(200..<300).contains(http.statusCode) {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line + "\n"
                            if body.count > 20_000 { break }
                        }
                        throw AIError.from(status: http.statusCode, body: body)
                    }
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        let event = c.provider.api == .anthropic ? try SSEParser.anthropic(line) : try SSEParser.openAI(line)
                        guard let event else { continue }
                        if event == .done { break }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch let error as URLError {
                    continuation.finish(throwing: unreachable(error, provider: c.provider))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func makeChatRequest(
        _ c: AIConnection, model: AIModel, system: String, history: [ChatTurn], effort: AIEffort
    ) throws -> URLRequest {
        let turns = merged(history)
        var body: [String: Any]
        var request: URLRequest

        switch c.provider.api {
        case .anthropic:
            request = URLRequest(url: c.baseURL.appendingPathComponent("v1/messages"))
            body = [
                "model": model.id,
                "max_tokens": min(model.maxOutput ?? 8192, 64_000),
                "stream": true,
                "messages": turns.map { ["role": $0.role.rawValue, "content": $0.text] },
                // Lets the service reuse the cached conversation prefix.
                "cache_control": ["type": "ephemeral"],
            ]
            if !system.isEmpty { body["system"] = system }
            if AIEffort.isSupported(by: model.id) { body["output_config"] = ["effort": effort.rawValue] }
            if fallbackModels.contains(model.id) {
                // If the model declines, the server continues on a fallback model by itself.
                body["fallbacks"] = "default"
                request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            }
        case .openAI:
            request = URLRequest(url: c.baseURL.appendingPathComponent("chat/completions"))
            var messages: [[String: String]] = []
            if !system.isEmpty { messages.append(["role": "system", "content": system]) }
            messages += turns.map { ["role": $0.role.rawValue, "content": $0.text] }
            body = ["model": model.id, "messages": messages, "stream": true]
        }

        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        applyHeaders(&request, c)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Turns must alternate user/assistant and start with the user.
    private static func merged(_ history: [ChatTurn]) -> [ChatTurn] {
        var out: [ChatTurn] = []
        for turn in history where !turn.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let last = out.last, last.role == turn.role {
                out[out.count - 1] = ChatTurn(role: last.role, text: last.text + "\n\n" + turn.text)
            } else {
                out.append(turn)
            }
        }
        while out.first?.role == .assistant { out.removeFirst() }
        return out
    }

    // MARK: - Networking

    private static func applyHeaders(_ request: inout URLRequest, _ c: AIConnection) {
        switch c.provider.api {
        case .anthropic:
            if let key = c.apiKey { request.setValue(key, forHTTPHeaderField: "x-api-key") }
            request.setValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
        case .openAI:
            if let key = c.apiKey, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
            if c.provider == .openrouter { request.setValue("Vela", forHTTPHeaderField: "X-Title") }
        }
    }

    private static func send(_ request: URLRequest, provider: AIProvider) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw AIError.from(status: code, body: String(data: data, encoding: .utf8) ?? "")
            }
            return data
        } catch let error as URLError {
            throw unreachable(error, provider: provider)
        }
    }

    private static func unreachable(_ error: URLError, provider: AIProvider) -> Error {
        if error.code == .cancelled { return CancellationError() }
        if provider.isLocal {
            return AIError.unreachable("\(provider.name) isn't responding. Make sure it's open on your Mac and its server is running.")
        }
        return AIError.unreachable("Can't reach \(provider.name). Check your internet connection.")
    }
}
