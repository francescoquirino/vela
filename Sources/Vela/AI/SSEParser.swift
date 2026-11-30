import Foundation

/// One piece of the streamed response, already translated from the provider's format.
enum AIStreamEvent: Equatable {
    case text(String)
    case thinking
    case stop(String)
    case done
}

enum AIError: LocalizedError, Equatable {
    case missingKey
    case badURL
    case unreachable(String)
    case http(Int, String)
    case service(String)
    case noModels

    var errorDescription: String? {
        switch self {
        case .missingKey: return "The API key is missing."
        case .badURL: return "The service address isn't valid."
        case .unreachable(let detail): return detail
        case .noModels: return "The service didn't return any usable models."
        case .service(let message): return message
        case .http(let code, let message):
            let lower = message.lowercased()
            let keyProblem = lower.contains("api key") || lower.contains("api_key") || lower.contains("apikey")
            switch code {
            case 401, 403: return "Invalid key or missing permissions. \(message)"
            case 400 where keyProblem: return "Invalid key or missing permissions. \(message)"
            case 404: return "Model or address not found. \(message)"
            case 429: return "Rate limit reached or credit exhausted. Try again shortly. \(message)"
            case 500...599: return "The service is overloaded or unavailable. Try again shortly. \(message)"
            default: return "Error \(code). \(message)"
            }
        }
    }

    /// Extracts a readable message from an error body (Anthropic, OpenAI, Gemini…).
    static func from(status: Int, body: String) -> AIError {
        AIError.http(status, extractMessage(body) ?? "")
    }

    static func extractMessage(_ body: String) -> String? {
        guard let data = body.data(using: .utf8), let json = try? JSONSerialization.jsonObject(with: data) else {
            let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : String(trimmed.prefix(240))
        }
        func search(_ value: Any) -> String? {
            if let dict = value as? [String: Any] {
                if let m = dict["message"] as? String { return m }
                for key in ["error", "detail"] {
                    if let inner = dict[key] {
                        if let s = inner as? String { return s }
                        if let found = search(inner) { return found }
                    }
                }
            } else if let array = value as? [Any] {
                for item in array { if let found = search(item) { return found } }
            }
            return nil
        }
        return search(json)
    }
}

/// Line-by-line Server-Sent Events parsing.
enum SSEParser {
    static func payload(_ line: String) -> String? {
        guard line.hasPrefix("data:") else { return nil }
        var rest = line.dropFirst(5)
        if rest.first == " " { rest = rest.dropFirst() }
        return String(rest)
    }

    private static func object(_ payload: String) -> [String: Any]? {
        guard let data = payload.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Anthropic's Messages API (Claude).
    static func anthropic(_ line: String) throws -> AIStreamEvent? {
        guard let p = payload(line), let obj = object(p), let type = obj["type"] as? String else { return nil }
        switch type {
        case "content_block_start":
            if let block = obj["content_block"] as? [String: Any], (block["type"] as? String) == "thinking" {
                return .thinking
            }
            return nil
        case "content_block_delta":
            if let delta = obj["delta"] as? [String: Any],
               (delta["type"] as? String) == "text_delta",
               let text = delta["text"] as? String {
                return .text(text)
            }
            return nil
        case "message_delta":
            if let delta = obj["delta"] as? [String: Any], let reason = delta["stop_reason"] as? String {
                return .stop(reason)
            }
            return nil
        case "message_stop":
            return .done
        case "error":
            let message = (obj["error"] as? [String: Any])?["message"] as? String
            throw AIError.service(message ?? "The service returned an error.")
        default:
            return nil
        }
    }

    /// OpenAI-compatible Chat Completions (OpenAI, Gemini, Mistral, Groq, OpenRouter, DeepSeek, xAI, Ollama…).
    static func openAI(_ line: String) throws -> AIStreamEvent? {
        guard let p = payload(line) else { return nil }
        if p.trimmingCharacters(in: .whitespaces) == "[DONE]" { return .done }
        guard let obj = object(p) else { return nil }
        if let error = obj["error"] {
            let message = (error as? [String: Any])?["message"] as? String ?? (error as? String)
            throw AIError.service(message ?? "The service returned an error.")
        }
        guard let choice = (obj["choices"] as? [[String: Any]])?.first else { return nil }
        if let delta = choice["delta"] as? [String: Any] {
            if let text = delta["content"] as? String, !text.isEmpty { return .text(text) }
            let reasoning = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String)
            if let reasoning, !reasoning.isEmpty { return .thinking }
        }
        if let reason = choice["finish_reason"] as? String { return .stop(reason) }
        return nil
    }
}
