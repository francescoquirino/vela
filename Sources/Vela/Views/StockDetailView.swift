import SwiftUI

struct StockDetailView: View {
    @Environment(PortfolioStore.self) private var store
    let symbol: String

    @State private var range: ChartRange = .month
    @State private var series: ChartSeries?
    @State private var seriesRange: ChartRange?
    @State private var dayQuote: Quote?
    @State private var loadError: String?
    @State private var loading = false
    @State private var showMore = false
    @State private var showAdd = false
    @State private var confirmRemove = false

    private var quote: Quote? { dayQuote ?? store.histories[symbol]?.quote ?? series?.quote }
    private var position: Position? { store.position(symbol) }
    private var name: String { quote?.displayName ?? store.info(symbol)?.name ?? symbol }

    private var rangeChange: Double? {
        guard let pts = series?.points, let first = pts.first?.close, let last = pts.last?.close, first > 0 else { return nil }
        return last / first - 1
    }

    var body: some View {
        PageScroll {
            header
            chartCard
            if let position { PositionSummaryCard(position: position) }
            MoreDetailsButton(isExpanded: $showMore)
            if showMore {
                details
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -10)), removal: .opacity))
            }
        }
        .navigationTitle(name)
        .navigationSubtitle(symbol)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.toggleWatch(symbol, info: quote.map { InstrumentInfo(quote: $0) })
                } label: {
                    Label(
                        store.isWatched(symbol) ? "Unwatch" : "Watch",
                        systemImage: store.isWatched(symbol) ? "star.fill" : "star"
                    )
                }
                .help(store.isWatched(symbol) ? "Remove from watchlist" : "Add to watchlist")

                Button { showAdd = true } label: {
                    Label("Add to portfolio", systemImage: "plus")
                }
                .help("Record a purchase")
            }
        }
        .sheet(isPresented: $showAdd) {
            AddHoldingSheet(symbol: symbol, knownName: name, knownQuote: quote)
                .environment(store)
        }
        .confirmationDialog("Remove \(name) from your portfolio?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { store.removePosition(symbol) }
        } message: {
            Text("All purchases recorded for this stock will be deleted.")
        }
        .task(id: range) { await load(range) }
        .task { await loadDayQuote() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                TickerBadge(symbol: symbol, name: name, size: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.system(size: 24, weight: .semibold)).tracking(-0.3)
                    Text([symbol, quote?.exchange, quote?.currency].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if store.isWatched(symbol) {
                    Label("Watching", systemImage: "star.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.star)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.star.opacity(0.12), in: Capsule())
                }
            }

            if let q = quote {
                VStack(alignment: .leading, spacing: 9) {
                    Text(Fmt.price(q.price, q.currency))
                        .font(.system(size: 48, weight: .semibold))
                        .tracking(-1)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: q.price))
                    HStack(spacing: 9) {
                        TrendPill(text: "\(Fmt.signedMoney(q.change, q.currency))  \(Fmt.pct(q.changePct))", value: q.change)
                        Text("today").foregroundStyle(.secondary)
                        if range != .day, let rc = rangeChange, seriesRange == range {
                            Text("·").foregroundStyle(.tertiary)
                            Text(Fmt.pct(rc))
                                .fontWeight(.semibold)
                                .monospacedDigit()
                                .foregroundStyle(Color.trend(rc))
                            Text(range.phrase).foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.surfaceHover).frame(width: 220, height: 46)
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.surface).frame(width: 160, height: 20)
                }
            }
        }
    }

    // MARK: - Chart

    private var chartCard: some View {
        let pts = series?.points ?? []
        let up: Bool = {
            if range == .day, let q = quote { return q.price >= q.previousClose }
            return (rangeChange ?? 0) >= 0
        }()
        let tint = up ? Color.gain : Color.loss
        let currency = quote?.currency ?? ""
        let r = range

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Price").font(.headline)
                if loading { ProgressView().controlSize(.mini).padding(.leading, 4) }
                Spacer()
                Picker("Range", selection: $range) {
                    ForEach(ChartRange.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            ZStack {
                if pts.count > 1 {
                    TrendChart(
                        points: pts.enumerated().map { TrendPoint(id: $0.offset, date: $0.element.date, value: $0.element.close) },
                        color: tint,
                        baseline: seriesRange == .day ? quote?.previousClose : nil,
                        axisDate: { Self.axisLabel($0, r) },
                        hoverDate: { Self.hoverLabel($0, r) },
                        valueText: { Fmt.price($0, currency) }
                    )
                    .opacity(loading && seriesRange != range ? 0.35 : 1)
                } else if let loadError {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(.secondary)
                        Text(loadError).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button("Try again") { Task { await load(range) } }
                    }
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(height: 290)
            .frame(maxWidth: .infinity)
            .animation(.easeOut(duration: 0.2), value: seriesRange)

            if seriesRange == .day {
                LegendSwatch(color: .secondary, label: "Previous close", dashed: true)
            }
        }
        .card(padding: 22)
    }

    private static func axisLabel(_ d: Date, _ r: ChartRange) -> String {
        switch r {
        case .day: Fmt.time(d)
        case .week: Fmt.weekdayDay(d)
        case .month, .sixMonths: Fmt.dayShort(d)
        case .year, .fiveYears: Fmt.monthYear(d)
        }
    }

    private static func hoverLabel(_ d: Date, _ r: ChartRange) -> String {
        switch r {
        case .day, .week: Fmt.dayTime(d)
        case .fiveYears: "Week of \(Fmt.day(d))"
        default: Fmt.day(d)
        }
    }

    // MARK: - Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let q = quote {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Statistics").font(.headline)
                    HStack(alignment: .top, spacing: 32) {
                        if let lo = q.dayLow, let hi = q.dayHigh, hi > lo {
                            RangeBar(title: "Today's range", low: lo, high: hi, current: q.price) { Fmt.price($0, q.currency) }
                        }
                        if let lo = q.yearLow, let hi = q.yearHigh, hi > lo {
                            RangeBar(title: "52-week range", low: lo, high: hi, current: q.price) { Fmt.price($0, q.currency) }
                        }
                    }
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 16) {
                        GridRow {
                            StatCell("Previous close", Fmt.price(q.previousClose, q.currency))
                            StatCell("Volume", q.volume.map { Fmt.compact($0) } ?? "—")
                            StatCell("Exchange", q.exchange.isEmpty ? "—" : q.exchange)
                        }
                        GridRow {
                            StatCell("Currency", q.currency)
                            StatCell("Last trade", Fmt.dayTime(q.marketTime))
                            StatCell("FX rate", q.currency == "EUR" ? "—" : "1 € = \(Fmt.money(store.fx.latest(q.currency), q.currency, decimals: 4))")
                        }
                    }
                }
                .card(padding: 22)
            }

            if let position { LotsCard(position: position) }

            if position != nil {
                Button(role: .destructive) { confirmRemove = true } label: {
                    Label("Remove from portfolio", systemImage: "trash")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.loss)
                .padding(.leading, 4)
            }
        }
    }

    // MARK: - Data

    private func load(_ r: ChartRange) async {
        loading = true
        defer { loading = false }
        do {
            let s = try await MarketService.shared.series(symbol, range: r)
            guard r == range else { return }
            series = s
            seriesRange = r
            loadError = nil
            if r == .day { dayQuote = s.quote }
        } catch {
            guard r == range else { return }
            loadError = (error as? LocalizedError)?.errorDescription ?? "Couldn't load the data."
        }
    }

    private func loadDayQuote() async {
        guard dayQuote == nil else { return }
        if let s = try? await MarketService.shared.series(symbol, range: .day) { dayQuote = s.quote }
    }
}

// MARK: - Position

struct PositionSummaryCard: View {
    let position: Position

    var body: some View {
        let p = position
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Your position").font(.headline)
                Spacer()
                Text("\(Fmt.qty(p.quantity)) shares · \(Fmt.pct(p.weight, signed: false, decimals: 1)) of portfolio")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 0) {
                Metric(title: "Value", value: Fmt.eur(p.value), detail: "\(Fmt.qty(p.quantity)) × \(Fmt.price(p.price, p.currency))")
                Divider()
                Metric(title: "Gain", value: Fmt.signedEUR(p.gain), detail: Fmt.pct(p.gainPct), tint: Color.trend(p.gain))
                Divider()
                Metric(title: "Today", value: Fmt.signedEUR(p.dayChange), detail: Fmt.pct(p.dayChangePct), tint: Color.trend(p.dayChange))
                Divider()
                Metric(title: "Avg. price", value: Fmt.price(p.avgPrice, p.currency), detail: "Invested \(Fmt.eur(p.cost))")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, -16)
        }
        .card(padding: 22)
    }
}

struct LotsCard: View {
    @Environment(PortfolioStore.self) private var store
    let position: Position
    @State private var pendingDelete: Lot?

    var body: some View {
        let p = position
        VStack(alignment: .leading, spacing: 14) {
            Text("Your purchases").font(.headline)
            Grid(alignment: .trailing, horizontalSpacing: 28, verticalSpacing: 10) {
                GridRow {
                    Text("Date").gridColumnAlignment(.leading)
                    Text("Quantity")
                    Text("Price")
                    Text("Invested")
                    Text("Value today")
                    Text("Gain")
                    Color.clear.frame(width: 16, height: 1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                Divider()

                ForEach(p.lots) { lot in
                    let cost = lot.quantity * lot.price / store.fx.rate(p.currency, on: lot.date)
                    let value = lot.quantity * p.price / store.fx.latest(p.currency)
                    GridRow {
                        Text(Fmt.day(lot.date))
                        Text(Fmt.qty(lot.quantity))
                        Text(Fmt.price(lot.price, p.currency))
                        Text(Fmt.eur(cost))
                        Text(Fmt.eur(value))
                        Text(Fmt.signedEUR(value - cost)).foregroundStyle(Color.trend(value - cost))
                        Button { pendingDelete = lot } label: {
                            Image(systemName: "trash").font(.system(size: 11))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tertiary)
                        .help("Delete this purchase")
                    }
                    .monospacedDigit()
                }
            }
        }
        .card(padding: 22)
        .confirmationDialog(
            "Delete the purchase from \(pendingDelete.map { Fmt.day($0.date) } ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let lot = pendingDelete { store.removeLot(lot.id) }
                pendingDelete = nil
            }
        } message: {
            Text("Other purchases of this stock are kept.")
        }
    }
}
