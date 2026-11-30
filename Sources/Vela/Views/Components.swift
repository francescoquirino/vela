import SwiftUI
import AppKit

/// Scrolling container with a comfortable reading width.
struct PageScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24, content: content)
                .padding(.horizontal, 36)
                .padding(.top, 18)
                .padding(.bottom, 48)
                .frame(maxWidth: 1240, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
    }
}

/// Round stock logo; if no logo exists, a round monogram in Vela's tones.
struct TickerBadge: View {
    @Environment(PortfolioStore.self) private var store
    let symbol: String
    let name: String
    var size: CGFloat = 34

    var body: some View {
        let logo = LogoStore.shared.logos[symbol]
        ZStack {
            if let logo {
                if logo.fullBleed {
                    Image(nsImage: logo.image)
                        .resizable()
                        .interpolation(.high)
                        .antialiased(true)
                        .scaledToFill()
                } else {
                    Circle().fill(Color.white)
                    Image(nsImage: logo.image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(size * 0.18)
                }
            } else {
                Circle().fill(store.tone(for: symbol).gradient)
                Text(initial)
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .animation(.easeOut(duration: 0.25), value: logo != nil)
        .task(id: symbol) { LogoStore.shared.ensure(symbol) }
        .accessibilityHidden(true)
    }

    private var initial: String {
        let c = name.first(where: { $0.isLetter }) ?? symbol.first ?? "?"
        return String(c).uppercased()
    }
}

struct TrendPill: View {
    let text: String
    let value: Double
    var compact = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: value < 0 ? "arrow.down.right" : "arrow.up.right")
                .font(.system(size: compact ? 8.5 : 9.5, weight: .heavy))
            Text(text).monospacedDigit()
        }
        .font(.system(size: compact ? 11.5 : 13, weight: .semibold))
        .foregroundStyle(Color.trend(value))
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 2.5 : 4)
        .background(Color.trend(value).opacity(0.13), in: Capsule())
    }
}

struct BetaBadge: View {
    var body: some View {
        Text("BETA")
            .font(.system(size: 9, weight: .bold))
            .tracking(0.9)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.35)))
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var detail: String? = nil
    var tint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 20, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint ?? .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
    }
}

struct StatCell: View {
    let title: String
    let value: String

    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Metric: View {
    let title: String
    let value: String
    var detail: String? = nil
    var tint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 18, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint ?? .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let detail {
                Text(detail).font(.caption).monospacedDigit().foregroundStyle(tint ?? .secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }
}

struct MoreDetailsButton: View {
    @Binding var isExpanded: Bool
    @State private var hovering = false

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) { isExpanded.toggle() }
        } label: {
            HStack(spacing: 7) {
                Text(isExpanded ? "Show less" : "Show more details")
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(hovering ? Color.surfaceHover : Color.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.hairline))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .frame(maxWidth: .infinity)
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            if values.count > 1, let lo = values.min(), let hi = values.max() {
                let span = max(hi - lo, 1e-9)
                let inset: CGFloat = 2
                let h = geo.size.height - inset * 2
                Path { path in
                    for (i, v) in values.enumerated() {
                        let x = geo.size.width * CGFloat(i) / CGFloat(values.count - 1)
                        let y = inset + h * (1 - CGFloat((v - lo) / span))
                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct RangeBar: View {
    let title: String
    let low: Double
    let high: Double
    let current: Double
    let format: (Double) -> String

    var body: some View {
        let t = high > low ? min(max((current - low) / (high - low), 0), 1) : 0.5
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08)).frame(height: 4)
                    Capsule()
                        .fill(LinearGradient(colors: [Color.loss.opacity(0.75), Color.gain.opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4, geo.size.width * t), height: 4)
                    Circle()
                        .fill(Color.primary)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                        .offset(x: (geo.size.width - 11) * t)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            HStack {
                Text(format(low))
                Spacer()
                Text(format(high))
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct HLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

struct LegendSwatch: View {
    let color: Color
    let label: String
    var dashed = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if dashed {
                    HLine().stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                } else {
                    Capsule().fill(color)
                }
            }
            .frame(width: 14, height: 3)
            Text(label)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

struct NoticeBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.callout)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct RefreshButton: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        Button {
            Task { await store.refresh(force: true) }
        } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .symbolEffect(.rotate, isActive: store.isLoading)
        .disabled(store.isLoading)
        .help("Refresh quotes (⌘R)")
    }
}

struct LoadingStateView: View {
    let message: String
    @State private var bob = false

    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .offset(y: bob ? -4 : 4)
                .animation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: bob)
            VStack(spacing: 6) {
                Text(message).font(.system(size: 17, weight: .semibold)).contentTransition(.opacity)
                Text("Real prices from Yahoo Finance · official ECB exchange rates")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ProgressView().controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { bob = true }
    }
}

struct SectionTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 30, weight: .semibold)).tracking(-0.4)
            Text(subtitle).foregroundStyle(.secondary)
        }
    }
}
