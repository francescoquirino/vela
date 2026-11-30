import SwiftUI

struct HoldingsView: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openStock) private var openStock
    @State private var sortOrder = [KeyPathComparator(\Position.value, order: .reverse)]
    @State private var selection: Position.ID?
    @State private var pendingRemoval: String?

    var body: some View {
        let rows = store.positions.sorted(using: sortOrder)
        let s = store.summary

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 34) {
                figure("Value", Fmt.eur(s.value))
                figure("Invested", Fmt.eur(s.cost))
                figure("Gain", Fmt.signedEUR(s.gain), tint: Color.trend(s.gain))
                figure("Today", Fmt.signedEUR(s.dayChange), tint: Color.trend(s.dayChange))
                Spacer()
                Text("Double-click a stock to open it")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 18)

            Divider()

            Table(rows, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Stock", value: \.name) { p in
                    HStack(spacing: 10) {
                        TickerBadge(symbol: p.symbol, name: p.name, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).fontWeight(.medium).lineLimit(1)
                            Text(p.symbol).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 5)
                }
                .width(min: 190, ideal: 230)

                TableColumn("Quantity", value: \.quantity) { p in
                    Text(Fmt.qty(p.quantity)).monospacedDigit()
                }
                .width(min: 60, ideal: 74)
                .alignment(.numeric)

                TableColumn("Avg. price", value: \.avgPrice) { p in
                    Text(Fmt.price(p.avgPrice, p.currency)).monospacedDigit().foregroundStyle(.secondary)
                }
                .alignment(.numeric)

                TableColumn("Price", value: \.price) { p in
                    Text(Fmt.price(p.price, p.currency)).monospacedDigit()
                }
                .alignment(.numeric)

                TableColumn("Today", value: \.dayChangePct) { p in
                    Text(Fmt.pct(p.dayChangePct)).monospacedDigit().foregroundStyle(Color.trend(p.dayChangePct))
                }
                .alignment(.numeric)

                TableColumn("Value", value: \.value) { p in
                    Text(Fmt.eur(p.value)).fontWeight(.semibold).monospacedDigit()
                }
                .alignment(.numeric)

                TableColumn("Gain", value: \.gain) { p in
                    Text(Fmt.signedEUR(p.gain)).monospacedDigit().foregroundStyle(Color.trend(p.gain))
                }
                .alignment(.numeric)

                TableColumn("Return", value: \.gainPct) { p in
                    Text(Fmt.pct(p.gainPct)).fontWeight(.medium).monospacedDigit().foregroundStyle(Color.trend(p.gain))
                }
                .alignment(.numeric)

                TableColumn("Weight", value: \.weight) { p in
                    HStack(spacing: 8) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule()
                                    .fill(store.tone(for: p.symbol))
                                    .frame(width: max(3, geo.size.width * CGFloat(p.weight)))
                            }
                        }
                        .frame(width: 44, height: 5)
                        Text(Fmt.pct(p.weight, signed: false, decimals: 1))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .width(min: 100, ideal: 110)
            }
            .tableStyle(.inset)
            .alternatingRowBackgrounds(.disabled)
            .contextMenu(forSelectionType: Position.ID.self) { ids in
                if let id = ids.first {
                    Button("Open details") { openStock(id) }
                    Divider()
                    Button("Remove from portfolio…", role: .destructive) { pendingRemoval = id }
                }
            } primaryAction: { ids in
                if let id = ids.first { openStock(id) }
            }
        }
        .navigationTitle("Holdings")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                RefreshButton()
                AddStockButton()
            }
        }
        .confirmationDialog(
            "Remove \(pendingRemoval.flatMap { store.position($0)?.name } ?? "this stock") from your portfolio?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
        ) {
            Button("Remove", role: .destructive) {
                if let s = pendingRemoval { store.removePosition(s) }
                pendingRemoval = nil
            }
        } message: {
            Text("All purchases recorded for this stock will be deleted.")
        }
    }

    private func figure(_ title: String, _ value: String, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint ?? .primary)
        }
    }
}
