import SwiftUI
import Observation

// MARK: - Shared search

@MainActor
@Observable
final class SearchModel {
    var query = ""
    private(set) var results: [SearchResult] = []
    private(set) var searching = false
    private(set) var error: String?

    var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Call from `.task(id: model.trimmed)`: waits until you stop typing, then searches.
    func run() async {
        let q = trimmed
        guard !q.isEmpty else {
            results = []
            error = nil
            searching = false
            return
        }
        searching = true
        try? await Task.sleep(for: .milliseconds(320))
        guard !Task.isCancelled else { return }
        do {
            let found = try await MarketService.shared.search(q)
            guard !Task.isCancelled else { return }
            results = found
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            self.error = (error as? LocalizedError)?.errorDescription ?? "Search isn't available right now."
        }
        searching = false
    }
}

struct SearchField: View {
    @Binding var text: String
    var searching: Bool
    var prompt = "Name or symbol, e.g. Ferrari, Apple, ENI.MI"
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 18))
                .focused(focused)
                .focusEffectDisabled()
            if searching {
                ProgressView().controlSize(.small)
            }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tertiary)
                .help("Clear")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(focused.wrappedValue ? Color.accentColor.opacity(0.6) : Color.hairline, lineWidth: focused.wrappedValue ? 1.5 : 1)
        )
        .animation(.easeOut(duration: 0.15), value: focused.wrappedValue)
    }
}

/// Searches for a stock and returns it through `onPick`.
struct StockPicker: View {
    var maxResults = 7
    let onPick: (SearchResult) -> Void

    @State private var model = SearchModel()
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SearchField(text: $model.query, searching: model.searching, focused: $focused)

            if model.trimmed.isEmpty {
                Text("Suggested").font(.caption).foregroundStyle(.secondary).padding(.leading, 4)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 10)], spacing: 10) {
                    ForEach(SearchView.popular.prefix(8)) { r in
                        PickChip(result: r) { onPick(r) }
                    }
                }
            } else if let error = model.error {
                NoticeBanner(text: error)
            } else if model.results.isEmpty {
                if !model.searching {
                    Text("No results for “\(model.trimmed)”.").foregroundStyle(.secondary).padding(.leading, 4)
                }
            } else {
                VStack(spacing: 2) {
                    ForEach(model.results.prefix(maxResults)) { r in
                        PickRow(result: r) { onPick(r) }
                    }
                }
                .card(padding: 8)
            }
        }
        .onAppear { focused = true }
        .task(id: model.trimmed) { await model.run() }
    }
}

struct PickChip: View {
    let result: SearchResult
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                TickerBadge(symbol: result.symbol, name: result.name, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(result.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(result.symbol).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(hovering ? Color.surfaceHover : Color.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.hairline))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct PickRow: View {
    let result: SearchResult
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                TickerBadge(symbol: result.symbol, name: result.name, size: 32)
                VStack(alignment: .leading, spacing: 1) {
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
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hovering ? Color.surfaceHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Purchase form

struct FieldRow<Control: View>: View {
    let title: String
    let detail: String?
    let control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            control
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

/// Quantity + purchase date; the price fills itself in with that day's close.
struct HoldingForm: View {
    @Environment(PortfolioStore.self) private var store

    let symbol: String
    let name: String
    var confirmTitle = "Add to portfolio"
    var cancelTitle = "Cancel"
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var quote: Quote?
    @State private var history: ChartSeries?
    @State private var quantity: Double = 1
    @State private var price: Double = 0
    @State private var date = Date()
    @State private var priceHint: String?

    init(symbol: String, name: String, knownQuote: Quote? = nil, confirmTitle: String = "Add to portfolio",
         cancelTitle: String = "Cancel", onDone: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.symbol = symbol
        self.name = name
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
        self.onDone = onDone
        self.onCancel = onCancel
        _quote = State(initialValue: knownQuote)
        _price = State(initialValue: knownQuote.map { Self.round2($0.price) } ?? 0)
    }

    private var currency: String { quote?.currency ?? store.info(symbol)?.currency ?? "EUR" }
    private var total: Double { quantity * price }
    private var totalEUR: Double { total / store.fx.rate(currency, on: date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                TickerBadge(symbol: symbol, name: name, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.system(size: 20, weight: .semibold))
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }

            VStack(spacing: 0) {
                FieldRow("Quantity", detail: "How many shares you bought") {
                    TextField("", value: $quantity, format: .number.locale(Fmt.locale))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 150)
                }
                Divider().padding(.leading, 16)
                FieldRow("Purchase date", detail: "The day you bought them") {
                    DatePicker("", selection: $date, in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .fixedSize()
                }
                Divider().padding(.leading, 16)
                FieldRow("Price per share", detail: "In \(currency), editable") {
                    TextField("", value: $price, format: .number.precision(.fractionLength(2...4)).locale(Fmt.locale))
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 150)
                }
            }
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))

            if let priceHint {
                Label(priceHint, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("Total invested").foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.money(total, currency))
                        .font(.system(size: 24, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: total))
                        .animation(.smooth, value: total)
                    if currency != "EUR" {
                        Text("≈ \(Fmt.eur(totalEUR)) at that day's ECB rate")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                Spacer()
                Button(cancelTitle, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                Button(confirmTitle, action: add)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(quantity <= 0 || price <= 0)
            }
        }
        .task { await loadData() }
        .onChange(of: date) { usePriceOfSelectedDay() }
        .animation(.easeOut(duration: 0.2), value: priceHint)
    }

    private var subtitle: String {
        guard let q = quote else { return symbol }
        return [symbol, q.exchange, "now \(Fmt.price(q.price, q.currency))"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    private func loadData() async {
        if quote == nil, let s = try? await MarketService.shared.series(symbol, range: .day) {
            quote = s.quote
        }
        if price == 0, let q = quote { price = Self.round2(q.price) }
        history = try? await MarketService.shared.history(symbol)
        if !Calendar.current.isDateInToday(date) { usePriceOfSelectedDay() }
    }

    /// With a past date, suggests the real closing price of that day.
    private func usePriceOfSelectedDay() {
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            if let q = quote { price = Self.round2(q.price) }
            priceHint = nil
            return
        }
        guard let pts = history?.points else { return }
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: date)) ?? date
        if let point = pts.last(where: { $0.date < end }) {
            price = Self.round2(point.close)
            let same = cal.isDate(point.date, inSameDayAs: date)
            priceHint = same
                ? "Closing price on \(Fmt.day(point.date)). If you paid a different price, edit it."
                : "The market was closed that day: using the close from \(Fmt.day(point.date))."
        } else {
            priceHint = "No price available for that date: enter it yourself."
        }
    }

    private func add() {
        let info = quote.map { InstrumentInfo(quote: $0) } ?? store.info(symbol)
        store.addLot(symbol: symbol, info: info, quantity: quantity, price: price, date: date)
        onDone()
    }
}

// MARK: - Sheets

/// Adding from an already open stock page.
struct AddHoldingSheet: View {
    @Environment(\.dismiss) private var dismiss
    let symbol: String
    let knownName: String
    let knownQuote: Quote?

    var body: some View {
        HoldingForm(symbol: symbol, name: knownName, knownQuote: knownQuote, onDone: { dismiss() }, onCancel: { dismiss() })
            .padding(26)
            .frame(width: 500)
    }
}

/// Adding from scratch: first search for the stock, then enter quantity and date.
struct AddStockSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var picked: SearchResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let picked {
                HoldingForm(
                    symbol: picked.symbol,
                    name: picked.name,
                    cancelTitle: "Back",
                    onDone: { dismiss() },
                    onCancel: { withAnimation(.snappy) { self.picked = nil } }
                )
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Add a stock").font(.system(size: 22, weight: .semibold))
                        Text("Search for the stock you bought.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                StockPicker(maxResults: 6) { r in
                    withAnimation(.snappy) { picked = r }
                }
                .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .padding(26)
        .frame(width: 580)
        .frame(minHeight: picked == nil ? 470 : 0, alignment: .top)
    }
}
