import SwiftUI
import Charts
import AppKit

struct OverviewView: View {
    @Environment(PortfolioStore.self) private var store
    @State private var range: PortfolioRange = .threeMonths
    @State private var sort: PositionSort = .value
    @State private var showDetails = false

    var body: some View {
        Group {
            if store.positions.isEmpty {
                if store.isLoading && !store.loadingMessage.isEmpty {
                    LoadingStateView(message: store.loadingMessage)
                } else if let error = store.errorMessage {
                    ContentUnavailableView {
                        Label("Quotes unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Try again") { Task { await store.retry() } }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    EmptyPortfolioView()
                }
            } else {
                PageScroll {
                    HeroHeader(summary: store.summary, isDemo: store.isDemo)
                    if store.isDemo { DemoBanner() }
                    if !store.loadingMessage.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text(store.loadingMessage).foregroundStyle(.secondary)
                        }
                    } else if let error = store.errorMessage {
                        NoticeBanner(text: error)
                    }
                    PortfolioChartCard(range: $range)
                    HoldingsListCard(sort: $sort)
                    MoreDetailsButton(isExpanded: $showDetails)
                    if showDetails {
                        OverviewInsights()
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -10)), removal: .opacity))
                    }
                }
            }
        }
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                RefreshButton()
                AddStockButton()
            }
        }
    }
}

struct AddStockButton: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        Button { store.showAddFlow = true } label: {
            Label("Add stock", systemImage: "plus")
        }
        .help("Add a stock you own (⌘N)")
    }
}

struct DemoBanner: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.star)
                .frame(width: 34, height: 34)
                .background(Color.star.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("You're looking at a demo portfolio").fontWeight(.semibold)
                Text("Randomly picked stocks and dates, real prices. Start over with your own stocks whenever you like.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Start over with my stocks") { store.askReset = true }
                .controlSize(.large)
        }
        .card(padding: 14)
    }
}

// MARK: - Header

struct HeroHeader: View {
    let summary: PortfolioSummary
    var isDemo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(isDemo ? "Demo portfolio" : "Your portfolio")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                BetaBadge()
            }
            Text(Fmt.eur(summary.value))
                .font(.system(size: 58, weight: .semibold))
                .tracking(-1.2)
                .monospacedDigit()
                .contentTransition(.numericText(value: summary.value))
                .animation(.smooth, value: summary.value)
            HStack(spacing: 26) {
                HeroMetric(title: "Total gain", amount: summary.gain, pct: summary.gainPct)
                Rectangle().fill(Color.hairline).frame(width: 1, height: 34)
                HeroMetric(title: "Today", amount: summary.dayChange, pct: summary.dayChangePct)
            }
        }
        .padding(.top, 6)
    }
}

struct HeroMetric: View {
    let title: String
    let amount: Double
    let pct: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 9) {
                Text(Fmt.signedEUR(amount))
                    .font(.system(size: 18, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.trend(amount))
                TrendPill(text: Fmt.pct(pct), value: pct)
            }
        }
    }
}

// MARK: - Portfolio chart

struct PortfolioChartCard: View {
    @Environment(PortfolioStore.self) private var store
    @Binding var range: PortfolioRange

    var body: some View {
        let series = store.valueSeries(range)
        let periodGain = (series.last?.gain ?? 0) - (series.first?.gain ?? 0)
        let tint = Color.trend(periodGain)
        let shortRange = range.isShort

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Performance").font(.headline)
                    HStack(spacing: 5) {
                        Text(Fmt.signedEUR(periodGain))
                            .fontWeight(.semibold)
                            .foregroundStyle(tint)
                            .monospacedDigit()
                        Text(range.phrase).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                Spacer()
                Picker("Range", selection: $range) {
                    ForEach(PortfolioRange.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            if series.count < 2 {
                VStack(spacing: 12) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("The chart starts from your first purchase")
                        .font(.system(size: 16, weight: .semibold))
                    Text("It fills in day by day. If you bought in the past, enter the real purchase date and Vela rebuilds the history from real prices.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 260)
            } else {
                TrendChart(
                    points: series.map { TrendPoint(id: $0.id, date: $0.date, value: $0.value, secondary: $0.invested) },
                    color: tint,
                    showsSecondary: true,
                    axisDate: { shortRange ? Fmt.dayShort($0) : Fmt.monthYear($0) },
                    hoverDate: { Fmt.day($0) },
                    valueText: { Fmt.eur($0) },
                    secondaryText: { p in p.secondary.map { "Gain " + Fmt.signedEUR(p.value - $0) } }
                )
                .frame(height: 260)

                HStack(spacing: 18) {
                    LegendSwatch(color: tint, label: "Portfolio value")
                    LegendSwatch(color: .secondary, label: "Invested capital", dashed: true)
                }
            }
        }
        .card(padding: 22)
    }
}

// MARK: - Holdings list

enum RowLayout {
    static let spark: CGFloat = 104
    static let value: CGFloat = 128
    static let gain: CGFloat = 128
}

struct HoldingsListCard: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openStock) private var openStock
    @Binding var sort: PositionSort

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center) {
                Text("Your stocks").font(.headline)
                Text("\(store.positions.count)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 1)
                    .background(Color.surfaceHover, in: Capsule())
                Spacer()
                Picker("Sort by", selection: $sort) {
                    ForEach(PositionSort.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
                .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 10)

            PositionColumnsHeader()

            VStack(spacing: 2) {
                ForEach(sort.apply(store.positions)) { position in
                    Button { openStock(position.symbol) } label: {
                        PositionRow(position: position)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card(padding: 12)
    }
}

struct PositionColumnsHeader: View {
    var body: some View {
        HStack(spacing: 16) {
            Text("Stock").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 50)
            Text("Past month").frame(width: RowLayout.spark)
            Text("Value").frame(width: RowLayout.value, alignment: .trailing)
            Text("Gain").frame(width: RowLayout.gain, alignment: .trailing)
            Color.clear.frame(width: 10, height: 1)
        }
        .font(.caption)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 10)
        .padding(.bottom, 2)
    }
}

struct PositionRow: View {
    let position: Position
    @State private var hovering = false

    var body: some View {
        let p = position
        let sparkTrend = (p.spark.last ?? 0) - (p.spark.first ?? 0)

        HStack(spacing: 16) {
            HStack(spacing: 14) {
                TickerBadge(symbol: p.symbol, name: p.name, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text("\(p.symbol) · \(Fmt.qty(p.quantity)) shares")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Sparkline(values: p.spark, color: Color.trend(sparkTrend))
                .frame(width: RowLayout.spark - 20, height: 26)
                .frame(width: RowLayout.spark)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.eur(p.value)).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                Text("\(Fmt.pct(p.dayChangePct)) today")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.trend(p.dayChangePct))
            }
            .frame(width: RowLayout.value, alignment: .trailing)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.signedEUR(p.gain))
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.trend(p.gain))
                Text(Fmt.pct(p.gainPct))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.trend(p.gain))
            }
            .frame(width: RowLayout.gain, alignment: .trailing)

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
                .frame(width: 10)
                .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovering ? Color.surfaceHover : Color.clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

// MARK: - More details

struct OverviewInsights: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        let s = store.summary
        let best = store.positions.max { $0.gainPct < $1.gainPct }

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                StatTile(
                    title: "Invested capital",
                    value: Fmt.eur(s.cost),
                    detail: store.firstBuyDate.map { "Since \(Fmt.day($0))" }
                )
                StatTile(
                    title: "Total return",
                    value: Fmt.pct(s.gainPct),
                    detail: Fmt.signedEUR(s.gain),
                    tint: Color.trend(s.gain)
                )
                StatTile(
                    title: "Stocks in profit",
                    value: "\(s.winners) of \(s.count)",
                    detail: s.winners * 2 >= s.count ? "Most are up" : "Most are down"
                )
                StatTile(
                    title: "Top performer",
                    value: best?.name ?? "—",
                    detail: best.map { Fmt.pct($0.gainPct) }
                )
            }
            HStack(alignment: .top, spacing: 18) {
                AllocationCard()
                PerformersCard()
            }
            .fixedSize(horizontal: false, vertical: true)
            CurrencyExposureCard()
        }
    }
}

struct AllocationCard: View {
    @Environment(PortfolioStore.self) private var store
    @State private var selectedAngle: Double?

    var body: some View {
        let items = store.positions
        let selected = selectedPosition(in: items)

        VStack(alignment: .leading, spacing: 18) {
            Text("Allocation").font(.headline)
            HStack(alignment: .center, spacing: 26) {
                Chart(items) { p in
                    SectorMark(angle: .value("Value", p.value), innerRadius: .ratio(0.68), angularInset: 1.5)
                        .cornerRadius(3)
                        .foregroundStyle(store.tone(for: p.symbol))
                        .opacity(selected == nil || selected?.symbol == p.symbol ? 1 : 0.3)
                }
                .chartAngleSelection(value: $selectedAngle)
                .chartLegend(.hidden)
                .frame(width: 164, height: 164)
                .overlay {
                    VStack(spacing: 2) {
                        if let sel = selected {
                            Text(Fmt.pct(sel.weight, signed: false, decimals: 1))
                                .font(.system(size: 20, weight: .semibold))
                                .monospacedDigit()
                            Text(sel.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: 92)
                        } else {
                            Text("\(items.count)").font(.system(size: 26, weight: .semibold))
                            Text("stocks").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .allowsHitTesting(false)
                }

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(items) { p in
                        HStack(spacing: 8) {
                            Circle().fill(store.tone(for: p.symbol)).frame(width: 8, height: 8)
                            Text(p.name).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(Fmt.pct(p.weight, signed: false, decimals: 1))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.callout)
                        .opacity(selected == nil || selected?.symbol == p.symbol ? 1 : 0.45)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 22)
    }

    private func selectedPosition(in items: [Position]) -> Position? {
        guard let angle = selectedAngle else { return nil }
        var running = 0.0
        for p in items {
            running += p.value
            if angle <= running { return p }
        }
        return items.last
    }
}

struct PerformersCard: View {
    @Environment(PortfolioStore.self) private var store
    @Environment(\.openStock) private var openStock

    var body: some View {
        let ranked = store.positions.sorted { $0.gainPct > $1.gainPct }
        let n = min(3, ranked.count)

        VStack(alignment: .leading, spacing: 14) {
            Text("Best and worst").font(.headline)
            group("Best", Array(ranked.prefix(n)))
            Divider()
            group("Worst", Array(ranked.suffix(n).reversed()))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 22)
    }

    private func group(_ title: String, _ items: [Position]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ForEach(items) { p in
                Button { openStock(p.symbol) } label: {
                    HStack(spacing: 10) {
                        TickerBadge(symbol: p.symbol, name: p.name, size: 24)
                        Text(p.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(Fmt.signedEUR(p.gain))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        TrendPill(text: Fmt.pct(p.gainPct, decimals: 1), value: p.gainPct, compact: true)
                            .frame(minWidth: 72, alignment: .trailing)
                    }
                    .font(.callout)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct CurrencyExposureCard: View {
    @Environment(PortfolioStore.self) private var store
    private let colors: [Color] = [Palette.tones[0], Palette.tones[4], Palette.tones[2], Palette.tones[3]]

    var body: some View {
        let groups = Dictionary(grouping: store.positions, by: \.currency)
            .map { (currency: $0.key, value: $0.value.reduce(0) { $0 + $1.value }) }
            .sorted { $0.value > $1.value }
        let total = max(groups.reduce(0) { $0 + $1.value }, 1)

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Currency exposure").font(.headline)
                Spacer()
                if let day = store.fx.lastDay {
                    Text("ECB rates from \(Fmt.day(day))").font(.caption).foregroundStyle(.secondary)
                }
            }
            GeometryReader { geo in
                let gaps = CGFloat(max(groups.count - 1, 0)) * 3
                HStack(spacing: 3) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { i, g in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(colors[i % colors.count])
                            .frame(width: max(4, (geo.size.width - gaps) * CGFloat(g.value / total)))
                    }
                }
            }
            .frame(height: 10)
            HStack(spacing: 26) {
                ForEach(Array(groups.enumerated()), id: \.offset) { i, g in
                    HStack(spacing: 7) {
                        Circle().fill(colors[i % colors.count]).frame(width: 8, height: 8)
                        Text(g.currency).fontWeight(.semibold)
                        Text(Fmt.pct(g.value / total, signed: false, decimals: 0)).monospacedDigit().foregroundStyle(.secondary)
                        Text(Fmt.eur(g.value, decimals: 0)).monospacedDigit().foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                if let usd = store.fx.rates["USD"]?.last {
                    Text("1 € = \(Fmt.money(usd, "USD", decimals: 4))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .card(padding: 22)
    }
}

struct EmptyPortfolioView: View {
    @Environment(PortfolioStore.self) private var store

    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            VStack(spacing: 8) {
                Text("Your portfolio is empty").font(.system(size: 26, weight: .semibold))
                Text("Add the stocks you own: all you need is the quantity and the purchase date.")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Button { store.showAddFlow = true } label: {
                    Label("Add a stock", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button("Show Tutorial Again") { store.restartTutorial() }
                    .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
