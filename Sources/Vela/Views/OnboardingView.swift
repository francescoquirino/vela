import SwiftUI
import AppKit

/// First-launch tutorial: welcome → how it works → add your stocks.
struct OnboardingView: View {
    @Environment(PortfolioStore.self) private var store
    @State private var page = 0
    @State private var forward = true
    @State private var picked: SearchResult?
    @State private var float = false

    private let pages = 3

    var body: some View {
        ZStack {
            OnboardingBackground()

            VStack(spacing: 0) {
                Spacer(minLength: 56)
                ZStack {
                    switch page {
                    case 0: welcome.transition(slide)
                    case 1: howItWorks.transition(slide)
                    default: addStocks.transition(slide)
                    }
                }
                .frame(maxWidth: page == 2 ? 640 : 600)
                Spacer(minLength: 28)
                footer
            }
            .padding(.horizontal, 48)
            .padding(.bottom, 36)
        }
        .foregroundStyle(.white)
        // Dark only inside the tutorial: it doesn't touch the window's appearance,
        // so the app comes back with the right colors afterwards.
        .environment(\.colorScheme, .dark)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }

    private var slide: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: forward ? 40 : -40)),
            removal: .opacity.combined(with: .offset(x: forward ? -40 : 40))
        )
    }

    private func go(_ target: Int) {
        forward = target > page
        withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { page = target }
    }

    // MARK: Page 1

    private var welcome: some View {
        VStack(spacing: 30) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 150, height: 150)
                .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
                .offset(y: float ? -7 : 7)
                .animation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: float)
                .onAppear { float = true }

            VStack(spacing: 14) {
                Text("Welcome to Vela")
                    .font(.system(size: 46, weight: .bold))
                    .tracking(-1)
                Text("Track your stocks with real prices and see at a glance how much you're making, in euros.")
                    .font(.system(size: 19))
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
        }
    }

    // MARK: Page 2

    private var howItWorks: some View {
        VStack(spacing: 34) {
            VStack(spacing: 10) {
                Text("How it works")
                    .font(.system(size: 38, weight: .bold))
                    .tracking(-0.8)
                Text("Three steps, then Vela takes care of the rest.")
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.7))
            }
            VStack(spacing: 14) {
                StepRow(number: 1, symbol: "magnifyingglass", title: "Search for a stock",
                        text: "Stocks and ETFs from around the world: Ferrari, Apple, ENI, MSCI World…")
                StepRow(number: 2, symbol: "calendar", title: "Enter quantity and date",
                        text: "Vela looks up that day's closing price for you. You can always edit it.")
                StepRow(number: 3, symbol: "chart.line.uptrend.xyaxis", title: "Watch your gains",
                        text: "Value, total gain and today's change. For more, there's “Show more details”.")
            }
        }
    }

    // MARK: Page 3

    private var addStocks: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                Text(store.positions.isEmpty ? "Add your stocks" : "Great, keep going")
                    .font(.system(size: 36, weight: .bold))
                    .tracking(-0.8)
                    .contentTransition(.opacity)
                Text("Search for a stock, then enter how many shares you own and when you bought them.")
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }

            Group {
                if let picked {
                    HoldingForm(
                        symbol: picked.symbol,
                        name: picked.name,
                        confirmTitle: "Add",
                        cancelTitle: "Back",
                        onDone: { withAnimation(.snappy) { self.picked = nil } },
                        onCancel: { withAnimation(.snappy) { self.picked = nil } }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    StockPicker(maxResults: 5) { r in
                        withAnimation(.snappy) { picked = r }
                    }
                    .transition(.opacity)
                }
            }
            .padding(22)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 14)

            if !store.positions.isEmpty {
                AddedStrip(positions: store.positions)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.snappy, value: store.positions.count)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 18) {
            HStack(spacing: 7) {
                ForEach(0..<pages, id: \.self) { i in
                    Capsule()
                        .fill(.white.opacity(i == page ? 0.95 : 0.25))
                        .frame(width: i == page ? 24 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: page)

            HStack(spacing: 12) {
                if page > 0 {
                    Button("Back") { go(page - 1) }
                        .buttonStyle(GhostPillStyle())
                }
                switch page {
                case 0:
                    Button("Get started") { go(1) }
                        .buttonStyle(PrimaryPillStyle())
                        .keyboardShortcut(.defaultAction)
                case 1:
                    Button("Add my stocks") { go(2) }
                        .buttonStyle(PrimaryPillStyle())
                        .keyboardShortcut(.defaultAction)
                default:
                    Button(store.positions.isEmpty ? "Go to portfolio" : "Go to portfolio · \(store.positions.count)") {
                        store.finishOnboarding()
                    }
                    .buttonStyle(PrimaryPillStyle())
                    .disabled(store.positions.isEmpty)
                    .opacity(store.positions.isEmpty ? 0.45 : 1)
                }
            }

            Group {
                if page == 0 {
                    if store.isLoading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(store.loadingMessage.isEmpty ? "Preparing the demo…" : store.loadingMessage)
                        }
                    } else {
                        Button("I'd like to try a demo portfolio first") {
                            Task { await store.generateDemo() }
                        }
                        .buttonStyle(.plain)
                        .underline()
                    }
                } else if page == 2 {
                    Button("Skip for now") { store.finishOnboarding() }
                        .buttonStyle(.plain)
                        .underline()
                } else {
                    Text(" ")
                }
            }
            .font(.callout)
            .foregroundStyle(.white.opacity(0.6))

            if let error = store.errorMessage, page == 0 {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Elements

private struct StepRow: View {
    let number: Int
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.76, blue: 0.36), Color(red: 1, green: 0.45, blue: 0.32)],
                                         startPoint: .top, endPoint: .bottom))
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color(red: 0.07, green: 0.15, blue: 0.26))
            }
            .frame(width: 50, height: 50)
            .overlay(alignment: .topTrailing) {
                Text("\(number)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.07, green: 0.15, blue: 0.26))
                    .frame(width: 19, height: 19)
                    .background(.white, in: Circle())
                    .offset(x: 4, y: -4)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(text).font(.system(size: 14)).foregroundStyle(.white.opacity(0.68)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.10)))
    }
}

private struct AddedStrip: View {
    let positions: [Position]

    var body: some View {
        VStack(spacing: 10) {
            Text("In your portfolio").font(.caption).foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 8) {
                ForEach(positions.prefix(6)) { p in
                    HStack(spacing: 7) {
                        TickerBadge(symbol: p.symbol, name: p.name, size: 22)
                        Text(p.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        Text("· \(Fmt.qty(p.quantity))").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.leading, 4)
                    .padding(.trailing, 11)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.1), in: Capsule())
                }
                if positions.count > 6 {
                    Text("+\(positions.count - 6)").font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }
}

struct PrimaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color(red: 0.07, green: 0.15, blue: 0.26))
            .padding(.horizontal, 30)
            .padding(.vertical, 13)
            .background(.white, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GhostPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 24)
            .padding(.vertical, 13)
            .background(.white.opacity(configuration.isPressed ? 0.16 : 0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
    }
}

/// The same sky as the icon: ink blue, a warm sun, a rising line.
struct OnboardingBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.13, green: 0.30, blue: 0.47), Color(red: 0.08, green: 0.20, blue: 0.33), Color(red: 0.03, green: 0.09, blue: 0.16)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [Color(red: 1, green: 0.79, blue: 0.47).opacity(0.30), .clear],
                center: UnitPoint(x: 0.84, y: 0.08), startRadius: 0, endRadius: 560
            )
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let pts: [CGPoint] = [
                    CGPoint(x: 0, y: h * 0.92), CGPoint(x: w * 0.14, y: h * 0.86), CGPoint(x: w * 0.22, y: h * 0.89),
                    CGPoint(x: w * 0.38, y: h * 0.78), CGPoint(x: w * 0.47, y: h * 0.82), CGPoint(x: w * 0.63, y: h * 0.68),
                    CGPoint(x: w * 0.72, y: h * 0.72), CGPoint(x: w * 0.88, y: h * 0.56), CGPoint(x: w, y: h * 0.50),
                ]
                Path { p in
                    p.move(to: pts[0])
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: 0, y: h))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [.white.opacity(0.05), .clear], startPoint: .top, endPoint: .bottom))
                Path { p in
                    p.move(to: pts[0])
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(.white.opacity(0.10), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
        .ignoresSafeArea()
    }
}
