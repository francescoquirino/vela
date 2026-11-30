import SwiftUI
import AppKit

/// Official service logos bundled with the app (Resources/ProviderLogos).
enum ProviderLogo {
    private static var cache: [AIProvider: NSImage] = [:]

    static func image(for provider: AIProvider) -> NSImage? {
        if let cached = cache[provider] { return cached }
        guard let url = Bundle.main.url(forResource: provider.rawValue, withExtension: "png", subdirectory: "ProviderLogos"),
              let image = NSImage(contentsOf: url)
        else { return nil }
        cache[provider] = image
        return image
    }
}

/// Round AI service logo: the real logo on a white disc, or a symbol for generic services.
struct ProviderBadge: View {
    let provider: AIProvider
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            if let logo = ProviderLogo.image(for: provider) {
                Circle().fill(Color.white)
                Image(nsImage: logo)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .padding(size * 0.2)
            } else {
                Circle().fill(provider.tint.gradient)
                if let letter = provider.glyph.letter {
                    Text(letter)
                        .font(.system(size: size * 0.46, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                } else if let symbol = provider.glyph.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.black.opacity(0.10), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.06), radius: size * 0.06, y: size * 0.03)
        .accessibilityHidden(true)
    }
}

struct BadgeChip: View {
    let badge: AIBadge

    var body: some View {
        Text(badge.label)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(badge.color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(badge.color.opacity(0.13), in: Capsule())
    }
}

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.04)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(Color.secondary)
                        .frame(width: 7, height: 7)
                        .opacity(0.25 + 0.75 * max(0, sin(t * 5 - Double(i) * 0.8)))
                }
            }
        }
        .frame(height: 20)
    }
}

struct ThinkingLabel: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .symbolEffect(.pulse, options: .repeating)
            Text("Thinking…")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

/// Lightweight Markdown: headings, lists, code blocks, bold, italics, links.
struct MarkdownText: View {
    let source: String

    private enum Block {
        case heading(Int, String)
        case bullet(String, Int)
        case numbered(String, String)
        case code(String)
        case paragraph(String)
        case rule
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .font(.system(size: 14.5))
        .lineSpacing(3)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: Block) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(.system(size: level <= 1 ? 18 : (level == 2 ? 16.5 : 15), weight: .semibold))
                .padding(.top, 4)
        case .bullet(let text, let depth):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(.secondary)
                inline(text)
            }
            .padding(.leading, CGFloat(depth) * 16)
        case .numbered(let number, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(number).monospacedDigit().foregroundStyle(.secondary)
                inline(text)
            }
        case .code(let code):
            Text(code)
                .font(.system(size: 12.5, design: .monospaced))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.hairline))
        case .paragraph(let text):
            inline(text)
        case .rule:
            Divider().padding(.vertical, 4)
        }
    }

    private func inline(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let attributed = try? AttributedString(markdown: text, options: options) {
            return Text(attributed)
        }
        return Text(text)
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var paragraph: [String] = []
        var code: [String]? = nil

        func flush() {
            if !paragraph.isEmpty {
                result.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
        }

        for rawLine in source.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let c = code {
                    result.append(.code(c.joined(separator: "\n")))
                    code = nil
                } else {
                    flush()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(rawLine)
                continue
            }
            if line.isEmpty {
                flush()
                continue
            }
            if line == "---" || line == "***" {
                flush()
                result.append(.rule)
                continue
            }
            if line.hasPrefix("#") {
                let level = line.prefix(while: { $0 == "#" }).count
                let text = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
                if level <= 6, !text.isEmpty {
                    flush()
                    result.append(.heading(level, text))
                    continue
                }
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                flush()
                let indent = rawLine.prefix(while: { $0 == " " }).count / 2
                result.append(.bullet(String(line.dropFirst(2)), min(indent, 3)))
                continue
            }
            if let dot = line.firstIndex(where: { $0 == "." || $0 == ")" }),
               line[line.startIndex..<dot].allSatisfy(\.isNumber),
               !line[line.startIndex..<dot].isEmpty,
               line.index(after: dot) < line.endIndex,
               line[line.index(after: dot)] == " " {
                flush()
                let number = String(line[...dot])
                let text = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
                result.append(.numbered(number, text))
                continue
            }
            paragraph.append(line)
        }
        if let c = code { result.append(.code(c.joined(separator: "\n"))) }
        flush()
        return result
    }
}
