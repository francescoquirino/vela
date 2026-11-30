import SwiftUI

enum AIProtocol {
    /// Anthropic's Messages API.
    case anthropic
    /// OpenAI-compatible Chat Completions, spoken by almost every other service.
    case openAI
}

enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case anthropic, openai, gemini, mistral, groq, openrouter, deepseek, xai, ollama, lmstudio, custom

    var id: String { rawValue }

    var name: String {
        switch self {
        case .anthropic: "Claude"
        case .openai: "ChatGPT"
        case .gemini: "Gemini"
        case .mistral: "Mistral"
        case .groq: "Groq"
        case .openrouter: "OpenRouter"
        case .deepseek: "DeepSeek"
        case .xai: "Grok"
        case .ollama: "Ollama"
        case .lmstudio: "LM Studio"
        case .custom: "Other service"
        }
    }

    var company: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openai: "OpenAI"
        case .gemini: "Google"
        case .mistral: "Mistral AI"
        case .groq: "Groq"
        case .openrouter: "OpenRouter"
        case .deepseek: "DeepSeek"
        case .xai: "xAI"
        case .ollama, .lmstudio: "On your Mac"
        case .custom: "OpenAI-compatible"
        }
    }

    var tagline: String {
        switch self {
        case .anthropic: "Careful reasoning and clear explanations"
        case .openai: "OpenAI's GPT models"
        case .gemini: "Google's Gemini models"
        case .mistral: "Fast European models"
        case .groq: "Extremely fast responses"
        case .openrouter: "Hundreds of models with one key"
        case .deepseek: "Great value for money"
        case .xai: "xAI's Grok models"
        case .ollama: "Local models, free and private"
        case .lmstudio: "Local models with a friendly app"
        case .custom: "Any service with an OpenAI-style API"
        }
    }

    var api: AIProtocol { self == .anthropic ? .anthropic : .openAI }

    var defaultBaseURL: String {
        switch self {
        case .anthropic: "https://api.anthropic.com"
        case .openai: "https://api.openai.com/v1"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
        case .mistral: "https://api.mistral.ai/v1"
        case .groq: "https://api.groq.com/openai/v1"
        case .openrouter: "https://openrouter.ai/api/v1"
        case .deepseek: "https://api.deepseek.com/v1"
        case .xai: "https://api.x.ai/v1"
        case .ollama: "http://localhost:11434/v1"
        case .lmstudio: "http://localhost:1234/v1"
        case .custom: "https://"
        }
    }

    var isLocal: Bool { self == .ollama || self == .lmstudio }
    var needsKey: Bool { !isLocal && self != .custom }
    var acceptsKey: Bool { !isLocal }
    var editableAddress: Bool { isLocal || self == .custom }

    var keyHint: String {
        switch self {
        case .anthropic: "sk-ant-…"
        case .openai, .deepseek, .openrouter: "sk-…"
        case .gemini: "AIza…"
        case .groq: "gsk_…"
        case .xai: "xai-…"
        default: "API key"
        }
    }

    var keyPage: URL? {
        switch self {
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .openai: URL(string: "https://platform.openai.com/api-keys")
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .mistral: URL(string: "https://console.mistral.ai/api-keys")
        case .groq: URL(string: "https://console.groq.com/keys")
        case .openrouter: URL(string: "https://openrouter.ai/keys")
        case .deepseek: URL(string: "https://platform.deepseek.com/api_keys")
        case .xai: URL(string: "https://console.x.ai")
        case .ollama: URL(string: "https://ollama.com/download")
        case .lmstudio: URL(string: "https://lmstudio.ai")
        case .custom: nil
        }
    }

    var localTip: String? {
        switch self {
        case .ollama: "Open Ollama on your Mac and download at least one model, for example with `ollama pull llama3.2`."
        case .lmstudio: "In LM Studio, load a model and start the local server (Developer tab)."
        case .custom: "Enter the API base URL, for example https://api.together.xyz/v1."
        default: nil
        }
    }

    // MARK: Appearance

    var tint: Color {
        switch self {
        case .anthropic: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .openai: Color(red: 0.13, green: 0.15, blue: 0.16)
        case .gemini: Color(red: 0.30, green: 0.47, blue: 0.96)
        case .mistral: Color(red: 0.98, green: 0.51, blue: 0.13)
        case .groq: Color(red: 0.95, green: 0.33, blue: 0.20)
        case .openrouter: Color(red: 0.39, green: 0.40, blue: 0.93)
        case .deepseek: Color(red: 0.30, green: 0.42, blue: 0.98)
        case .xai: Color(red: 0.08, green: 0.08, blue: 0.09)
        case .ollama: Color(red: 0.36, green: 0.38, blue: 0.42)
        case .lmstudio: Color(red: 0.47, green: 0.31, blue: 0.86)
        case .custom: Color(red: 0.33, green: 0.44, blue: 0.50)
        }
    }

    /// Fallback when the logo is unavailable (or for "Other service").
    var glyph: (letter: String?, symbol: String?) {
        switch self {
        case .anthropic: ("C", nil)
        case .openai: ("O", nil)
        case .gemini: (nil, "sparkle")
        case .mistral: ("M", nil)
        case .groq: (nil, "bolt.fill")
        case .openrouter: (nil, "arrow.triangle.branch")
        case .deepseek: ("D", nil)
        case .xai: ("X", nil)
        case .ollama: (nil, "laptopcomputer")
        case .lmstudio: (nil, "cpu")
        case .custom: (nil, "point.3.connected.trianglepath.dotted")
        }
    }

    // MARK: Models

    /// Keeps chat models only (drops embeddings, audio, images…).
    func keeps(_ id: String) -> Bool {
        let s = id.lowercased()
        let banned = ["embed", "tts", "whisper", "dall-e", "davinci", "babbage", "audio", "realtime", "transcribe",
                      "moderation", "image", "imagen", "aqa", "rerank", "guard", "ocr", "search-preview", "computer-use"]
        if banned.contains(where: { s.contains($0) }) { return false }
        switch self {
        case .openai: return s.hasPrefix("gpt-") || s.hasPrefix("o1") || s.hasPrefix("o3") || s.hasPrefix("o4") || s.hasPrefix("chatgpt")
        case .gemini: return s.contains("gemini") || s.contains("gemma")
        default: return true
        }
    }

    /// Models to list first, in order.
    var preferredIDs: [String] {
        switch self {
        case .anthropic: ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5", "claude-fable-5-2"]
        default: []
        }
    }

    func badge(for id: String) -> AIBadge? {
        let s = id.lowercased()
        if self == .anthropic {
            switch s {
            case "claude-opus-5-5": return .recommended
            case "claude-fable-5-2": return .mostCapable
            case "claude-sonnet-5-5": return .fast
            case "claude-haiku-5-5": return .cheap
            default: break
            }
        }
        if ["nano", "lite", "haiku", "mini", "flash", "small", "instant", "8b", "7b", "3b", "1b"].contains(where: { s.contains($0) }) {
            return .fast
        }
        if ["opus", "-pro", "large", "ultra", "fable", "reasoner"].contains(where: { s.contains($0) }) {
            return .powerful
        }
        return nil
    }

    func defaultModel(in models: [AIModel]) -> AIModel? {
        for id in preferredIDs { if let m = models.first(where: { $0.id == id }) { return m } }
        let dated = models.filter { $0.created != nil }.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }
        if let strong = dated.first(where: { badge(for: $0.id) != .fast }) { return strong }
        return dated.first ?? models.first
    }
}

enum AIBadge: Equatable {
    case recommended, mostCapable, fast, cheap, powerful

    var label: String {
        switch self {
        case .recommended: "Recommended"
        case .mostCapable: "Most capable"
        case .fast: "Fast"
        case .cheap: "Budget"
        case .powerful: "Powerful"
        }
    }

    var color: Color {
        switch self {
        case .recommended: .accentColor
        case .mostCapable: Color(red: 0.55, green: 0.36, blue: 0.86)
        case .fast: Color(red: 0.13, green: 0.62, blue: 0.56)
        case .cheap: Color(red: 0.78, green: 0.55, blue: 0.15)
        case .powerful: Color(red: 0.85, green: 0.42, blue: 0.30)
        }
    }
}

struct AIModel: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    var created: Date? = nil
    var contextWindow: Int? = nil
    var maxOutput: Int? = nil

    var contextLabel: String? {
        guard let c = contextWindow, c > 0 else { return nil }
        if c >= 1_000_000 { return "\(c / 1_000_000)M context" }
        return "\(c / 1000)K context"
    }
}

/// How much Claude should reason before answering (the `effort` parameter).
enum AIEffort: String, CaseIterable, Identifiable, Codable {
    case low, medium, high
    var id: Self { self }

    var label: String {
        switch self {
        case .low: "Quick"
        case .medium: "Balanced"
        case .high: "Thorough"
        }
    }

    /// Claude models that accept `output_config.effort`.
    static func isSupported(by modelID: String) -> Bool {
        let s = modelID.lowercased()
        let families = ["claude-fable", "claude-mythos", "claude-opus-5", "claude-sonnet-5", "claude-haiku-5",
                        "claude-opus-4-5", "claude-opus-4-6", "claude-opus-4-7", "claude-opus-4-8", "claude-sonnet-4-6"]
        return families.contains { s.hasPrefix($0) }
    }
}
