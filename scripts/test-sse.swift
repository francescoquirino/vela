// Tests for the streaming parser. The file has to be compiled as main.swift:
//   ./scripts/test.sh
import Foundation

var failures = 0
func check(_ name: String, _ condition: Bool) {
    print((condition ? "✓ " : "✗ ") + name)
    if !condition { failures += 1 }
}

// Claude (Messages API)
check("claude: text", try! SSEParser.anthropic(#"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}"#) == .text("Hello"))
check("claude: thinking", try! SSEParser.anthropic(#"data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#) == .thinking)
check("claude: stop", try! SSEParser.anthropic(#"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":12}}"#) == .stop("end_turn"))
check("claude: done", try! SSEParser.anthropic(#"data: {"type":"message_stop"}"#) == .done)
check("claude: event line ignored", try! SSEParser.anthropic("event: content_block_delta") == nil)
check("claude: ping ignored", try! SSEParser.anthropic(#"data: {"type":"ping"}"#) == nil)
check("claude: thinking delta ignored", try! SSEParser.anthropic(#"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#) == nil)
do {
    _ = try SSEParser.anthropic(#"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)
    check("claude: error thrown", false)
} catch {
    check("claude: error thrown", (error as? AIError) == .service("Overloaded"))
}

// OpenAI-compatible
check("openai: text", try! SSEParser.openAI(#"data: {"id":"x","choices":[{"index":0,"delta":{"content":"Hi"},"finish_reason":null}]}"#) == .text("Hi"))
check("openai: role without text", try! SSEParser.openAI(#"data: {"choices":[{"index":0,"delta":{"role":"assistant","content":""}}]}"#) == nil)
check("openai: reasoning", try! SSEParser.openAI(#"data: {"choices":[{"delta":{"reasoning_content":"hmm"}}]}"#) == .thinking)
check("openai: stop", try! SSEParser.openAI(#"data: {"choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}"#) == .stop("stop"))
check("openai: DONE", try! SSEParser.openAI("data: [DONE]") == .done)
check("openai: comment ignored", try! SSEParser.openAI(": OPENROUTER PROCESSING") == nil)
check("openai: no space after data:", try! SSEParser.openAI(#"data:{"choices":[{"delta":{"content":"x"}}]}"#) == .text("x"))

// Error messages
check("error: anthropic", AIError.extractMessage(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#) == "invalid x-api-key")
check("error: openai", AIError.extractMessage(#"{"error":{"message":"Incorrect API key provided","type":"invalid_request_error"}}"#) == "Incorrect API key provided")
check("error: gemini (array)", AIError.extractMessage(#"[{"error":{"code":400,"message":"API key not valid"}}]"#) == "API key not valid")

print(failures == 0 ? "\nAll tests pass." : "\n\(failures) test(s) failed.")
exit(failures == 0 ? 0 : 1)
