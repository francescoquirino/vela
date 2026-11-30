import SwiftUI

struct WatchlistView: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openStock) private var openStock
    @Environment(\.selectSection) private var selectSection

    var body: some View {
        Group {
            if store.watchlist.isEmpty {
                ContentUnavailableView {
                    Label("No stocks on your watchlist", systemImage: "star")
                } description: {
                    Text("Search for a stock and click the star to follow its price.")
                } actions: {
                    Button("Search for a stock") { selectSection(.search) }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                PageScroll {
                    SectionTitle(title: "Watchlist", subtitle: "Stocks you follow without owning them.")
                    VStack(spacing: 2) {
                        ForEach(store.watchlist, id: \.self) { symbol in
                            WatchRow(symbol: symbol)
                                .contentShape(Rectangle())
                                .onTapGesture { openStock(symbol) }
                        }
                    }
                    .card(padding: 10)
                }
            }
        }
        .navigationTitle("Watchlist")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { RefreshButton() }
        }
    }
}

struct WatchRow: View {
    @Environment(PortfolioStore.self) private var store
    let symbol: String
    @State private var hovering = false

    var body: some View {
        let h = store.histories[symbol]
        let q = h?.quote
        let name = q?.displayName ?? store.info(symbol)?.name ?? symbol
        let spark = h.map { Array($0.points.suffix(23).map(\.close)) } ?? []
        let sparkTrend = (spark.last ?? 0) - (spark.first ?? 0)

        HStack(spacing: 16) {
            HStack(spacing: 14) {
                TickerBadge(symbol: symbol, name: name, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text([symbol, q?.exchange ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Sparkline(values: spark, color: Color.trend(sparkTrend))
                .frame(width: RowLayout.spark - 20, height: 26)
                .frame(width: RowLayout.spark)

            VStack(alignment: .trailing, spacing: 2) {
                Text(q.map { Fmt.price($0.price, $0.currency) } ?? "—")
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                if let q {
                    Text("\(Fmt.pct(q.changePct)) today")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.trend(q.changePct))
                }
            }
            .frame(width: RowLayout.value, alignment: .trailing)

            Button { store.toggleWatch(symbol) } label: {
                Image(systemName: "star.fill").foregroundStyle(Color.star)
            }
            .buttonStyle(.borderless)
            .help("Remove from watchlist")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovering ? Color.surfaceHover : Color.clear)
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}
