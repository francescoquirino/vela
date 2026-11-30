import SwiftUI
import AppKit

extension Color {
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Tuned green and red: readable, never neon.
    static let gain = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.58, blue: 0.36, alpha: 1),
        dark: NSColor(srgbRed: 0.33, green: 0.84, blue: 0.58, alpha: 1)
    )
    static let loss = dynamic(
        light: NSColor(srgbRed: 0.83, green: 0.23, blue: 0.21, alpha: 1),
        dark: NSColor(srgbRed: 1.00, green: 0.45, blue: 0.42, alpha: 1)
    )
    static let surface = dynamic(light: NSColor(white: 0, alpha: 0.028), dark: NSColor(white: 1, alpha: 0.045))
    static let surfaceHover = dynamic(light: NSColor(white: 0, alpha: 0.05), dark: NSColor(white: 1, alpha: 0.08))
    static let hairline = dynamic(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 1, alpha: 0.09))
    static let star = Color(red: 0.96, green: 0.69, blue: 0.24)

    static func trend(_ value: Double) -> Color { value < 0 ? .loss : .gain }
}

/// A restrained palette for monograms and the allocation chart.
enum Palette {
    static let tones: [Color] = [
        Color(red: 0.22, green: 0.36, blue: 0.60), // ink
        Color(red: 0.80, green: 0.47, blue: 0.29), // terracotta
        Color(red: 0.23, green: 0.56, blue: 0.55), // lagoon
        Color(red: 0.52, green: 0.37, blue: 0.60), // plum
        Color(red: 0.78, green: 0.62, blue: 0.27), // ochre
        Color(red: 0.38, green: 0.55, blue: 0.36), // moss
        Color(red: 0.66, green: 0.31, blue: 0.36), // rust
        Color(red: 0.36, green: 0.44, blue: 0.50), // slate
    ]

    static func tone(for key: String) -> Color {
        let hash = key.unicodeScalars.reduce(5381) { ($0 &* 33 &+ Int($1.value)) & 0x7fff_ffff }
        return tones[hash % tones.count]
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.hairline))
    }
}

extension View {
    func card(padding: CGFloat = 20) -> some View { modifier(CardBackground(padding: padding)) }
}
