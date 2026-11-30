import SwiftUI

struct SearchView: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openStock) private var openStock

    @State private var model = SearchModel()
    @State private var addTarget: SearchResult?
    @FocusState private var focused: Bool

    static let popular: [SearchResult] = [
        SearchResult(symbol: "RACE.MI", name: "Ferrari", exchange: "Milan", kind: "Stock"),
        SearchResult(symbol: "ENI.MI", name: "Eni", exchange: "Milan", kind: "Stock"),
        SearchResult(symbol: "ISP.MI", name: "Intesa Sanpaolo", exchange: "Milan", kind: "Stock"),
        SearchResult(symbol: "AAPL", name: "Apple", exchange: "Nasdaq", kind: "Stock"),
        SearchResult(symbol: "NVDA", name: "NVIDIA", exchange: "Nasdaq", kind: "Stock"),
        SearchResult(symbol: "MSFT", name: "Microsoft", exchange: "Nasdaq", kind: "Stock"),
        SearchResult(symbol: "ASML.AS", name: "ASML", exchange: "Amsterdam", kind: "Stock"),
        SearchResult(symbol: "MC.PA", name: "LVMH", exchange: "Paris", kind: "Stock"),
        SearchResult(symbol: "TSLA", name: "Tesla", exchange: "Nasdaq", kind: "Stock"),
        SearchResult(symbol: "AMZN", name: "Amazon", exchange: "Nasdaq", kind: "Stock"),
        SearchResult(symbol: "SWDA.MI", name: "iShares Core MSCI World", exchange: "Milan", kind: "ETF"),
        SearchResult(symbol: "VWCE.DE", name: "Vanguard FTSE All-World", exchange: "Xetra", kind: "ETF"),
    ]

    var body: some View {
        PageScroll {
            SectionTitle(title: "Search", subtitle: "Stocks and ETFs from around the world, with real prices.")
            SearchField(text: $model.query, searching: model.searching, focused: $focused)
            if model.trimmed.isEmpty {
                popularSection
            } else {
                resultsSection
            }
        }
        .navigationTitle("Search")
        .onAppear { focused = true }
        .task(id: model.trimmed) { await model.run() }
        .sheet(item: $addTarget) { r in
            AddHoldingSheet(symbol: r.symbol, knownName: r.name, knownQuote: nil)
                .environment(store)
        }
    }

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Popular").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(Self.popular) { r in
                    PopularCard(result: r) { openStock(r.symbol) }
                }
            }
        }
    }

    @ViewBuilder private var resultsSection: some View {
        if let error = model.error {
            NoticeBanner(text: error)
        } else if model.results.isEmpty {
            if !model.searching {
                Text("No results for “\(model.trimmed)”.")
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
        } else {
            VStack(spacing: 2) {
                ForEach(model.results) { r in
                    SearchResultRow(
                        result: r,
                        onOpen: { openStock(r.symbol) },
                        onAdd: { addTarget = r }
                    )
                }
            }
            .card(padding: 10)
        }
    }
}

struct PopularCard: View {
    let result: SearchResult
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                TickerBadge(symbol: result.symbol, name: result.name, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text("\(result.symbol) · \(result.exchange)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .opacity(hovering ? 1 : 0)
            }
            .padding(14)
            .background(hovering ? Color.surfaceHover : Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct SearchResultRow: View {
    @Environment(PortfolioStore.self) private var store
    let result: SearchResult
    let onOpen: () -> Void
    let onAdd: () -> Void
    @State private var hovering = false

    var body: some View {
        let watched = store.isWatched(result.symbol)
        HStack(spacing: 14) {
            TickerBadge(symbol: result.symbol, name: result.name, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text([result.symbol, result.exchange].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(result.kind)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.surfaceHover, in: Capsule())
            if store.position(result.symbol) != nil {
                Text("In portfolio")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.gain)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.gain.opacity(0.12), in: Capsule())
            }
            Button {
                store.toggleWatch(result.symbol, info: InstrumentInfo(symbol: result.symbol, name: result.name, exchange: result.exchange, currency: ""))
            } label: {
                Image(systemName: watched ? "star.fill" : "star")
                    .foregroundStyle(watched ? Color.star : Color.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help(watched ? "Remove from watchlist" : "Add to watchlist")
            Button(action: onAdd) {
                Label("Add", systemImage: "plus")
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? Color.surfaceHover : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover { hovering = $0 }
    }
}
