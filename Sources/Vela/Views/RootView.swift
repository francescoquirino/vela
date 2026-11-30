import SwiftUI
import AppKit

enum SidebarItem: Hashable {
    case overview, holdings, watchlist, search, ai
    case stock(String)
}

struct StockRoute: Hashable {
    let symbol: String
}

struct OpenStockAction {
    var handler: (String) -> Void = { _ in }
    func callAsFunction(_ symbol: String) { handler(symbol) }
}

struct SelectSectionAction {
    var handler: (SidebarItem) -> Void = { _ in }
    func callAsFunction(_ item: SidebarItem) { handler(item) }
}

private struct OpenStockKey: EnvironmentKey {
    static let defaultValue = OpenStockAction()
}

private struct SelectSectionKey: EnvironmentKey {
    static let defaultValue = SelectSectionAction()
}

extension EnvironmentValues {
    var openStock: OpenStockAction {
        get { self[OpenStockKey.self] }
        set { self[OpenStockKey.self] = newValue }
    }

    var selectSection: SelectSectionAction {
        get { self[SelectSectionKey.self] }
        set { self[SelectSectionKey.self] = newValue }
    }
}

struct RootView: View {
    @Environment(PortfolioStore.self) private var store
    @State private var selection: SidebarItem? = .overview
    @State private var path: [StockRoute] = []

    var body: some View {
        @Bindable var store = store

        // No cross-fade: on macOS, animating the opacity of a NavigationSplitView
        // can leave text and AppKit controls undrawn.
        Group {
            if store.needsOnboarding {
                OnboardingView()
            } else {
                mainSplit
            }
        }
        .background(WindowMaximizer())
        .task { await store.start() }
        .sheet(isPresented: $store.showAddFlow) {
            AddStockSheet().environment(store)
        }
        .alert("Create a demo portfolio?", isPresented: $store.askRegenerate) {
            Button("Cancel", role: .cancel) {}
            Button("Create demo") { Task { await store.generateDemo() } }
        } message: {
            Text("Your current holdings will be replaced by randomly picked stocks, with real purchase dates and prices.")
        }
        .alert("Start over?", isPresented: $store.askReset) {
            Button("Cancel", role: .cancel) {}
            Button("Start over", role: .destructive) {
                selection = .overview
                store.resetAll()
            }
        } message: {
            Text("All your stocks and watchlist items will be deleted, and you'll see the welcome tutorial again.")
        }
    }

    private var mainSplit: some View {
        NavigationSplitView {
            SidebarView(selection: $selection)
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 320)
        } detail: {
            NavigationStack(path: $path) {
                detail
                    .navigationDestination(for: StockRoute.self) { route in
                        StockDetailView(symbol: route.symbol)
                    }
            }
        }
        .environment(\.openStock, OpenStockAction { symbol in path.append(StockRoute(symbol: symbol)) })
        .environment(\.selectSection, SelectSectionAction { item in selection = item })
        .onChange(of: selection) { path.removeAll() }
        .toolbarBackgroundVisibility(.automatic, for: .windowToolbar)
    }

    @ViewBuilder private var detail: some View {
        switch selection ?? .overview {
        case .overview: OverviewView()
        case .holdings: HoldingsView()
        case .watchlist: WatchlistView()
        case .search: SearchView()
        case .ai: AIView()
        case .stock(let symbol): StockDetailView(symbol: symbol).id(symbol)
        }
    }
}

/// On launch, sizes the window to the screen's full usable area.
struct WindowMaximizer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { MaximizingView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class MaximizingView: NSView {
        private var done = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard !done, let window, let screen = window.screen ?? NSScreen.main else { return }
            done = true
            DispatchQueue.main.async {
                window.setFrame(screen.visibleFrame, display: true, animate: false)
            }
        }
    }
}

struct SidebarView: View {
    @Environment(PortfolioStore.self) private var store
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Section {
                Label("Overview", systemImage: "chart.line.uptrend.xyaxis").tag(SidebarItem.overview)
                Label("Holdings", systemImage: "tablecells").tag(SidebarItem.holdings)
                Label("Watchlist", systemImage: "star").tag(SidebarItem.watchlist)
                Label("Search", systemImage: "magnifyingglass").tag(SidebarItem.search)
                Label("AI Assistant", systemImage: "sparkles").tag(SidebarItem.ai)
            }
            if !store.positions.isEmpty {
                Section("Your stocks") {
                    ForEach(store.positions) { position in
                        SidebarStockRow(position: position).tag(SidebarItem.stock(position.symbol))
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
    }
}

struct SidebarStockRow: View {
    let position: Position

    var body: some View {
        HStack(spacing: 9) {
            TickerBadge(symbol: position.symbol, name: position.name, size: 20)
            Text(position.name).lineLimit(1)
            Spacer(minLength: 4)
            Text(Fmt.pct(position.dayChangePct, decimals: 1))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.trend(position.dayChangePct))
        }
    }
}

struct SidebarFooter: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        HStack(spacing: 7) {
            if store.isLoading {
                ProgressView().controlSize(.mini)
                Text("Updating…")
            } else if let updated = store.lastUpdated {
                Circle()
                    .fill(store.errorMessage == nil ? Color.gain : Color.orange)
                    .frame(width: 6, height: 6)
                Text("Updated at \(Fmt.time(updated))")
            } else {
                Text("Waiting for data")
            }
            Spacer()
            BetaBadge()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
