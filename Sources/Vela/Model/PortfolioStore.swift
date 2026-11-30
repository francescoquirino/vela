import SwiftUI
import Observation

enum DemoPool {
    static let us = ["AAPL", "MSFT", "NVDA", "AMZN", "GOOGL", "META", "TSLA", "NFLX", "V", "KO", "NKE", "JPM"]
    static let eu = ["RACE.MI", "ENI.MI", "ISP.MI", "UCG.MI", "ENEL.MI", "STLAM.MI", "ASML.AS", "MC.PA", "SAP.DE"]
}

@MainActor
@Observable
final class PortfolioStore {
    private(set) var file: PortfolioFile
    private(set) var histories: [String: ChartSeries] = [:]
    private(set) var fx = FXTable()
    private(set) var isLoading = false
    private(set) var loadingMessage = ""
    private(set) var errorMessage: String?
    private(set) var lastUpdated: Date?
    private(set) var positions: [Position] = []
    private(set) var summary = PortfolioSummary()
    var askRegenerate = false
    var askReset = false
    var showAddFlow = false

    @ObservationIgnored private var toneIndex: [String: Int] = [:]
    @ObservationIgnored private var seriesCache: [PortfolioRange: [PortfolioPoint]] = [:]
    @ObservationIgnored private var started = false
    @ObservationIgnored private var autoRefresh: Task<Void, Never>?

    init() {
        file = Storage.loadPortfolio() ?? PortfolioFile()
        if let cached = FXService.cachedTable() { fx = cached }
        for symbol in allSymbols {
            if let h = MarketService.cachedHistory(symbol) { histories[symbol] = h }
        }
        lastUpdated = histories.values.map(\.fetchedAt).max()
        recompute()
    }

    // MARK: - Reading

    var heldSymbols: [String] { uniqueSymbols(file.lots.map(\.symbol)) }
    var allSymbols: [String] { uniqueSymbols(file.lots.map(\.symbol) + file.watchlist) }
    var watchlist: [String] { file.watchlist }
    var firstBuyDate: Date? { file.lots.map(\.date).min() }
    var needsOnboarding: Bool { !file.onboarded }
    var isDemo: Bool { file.isDemo }

    func info(_ symbol: String) -> InstrumentInfo? { file.instruments[symbol] }
    func position(_ symbol: String) -> Position? { positions.first { $0.symbol == symbol } }
    func isWatched(_ symbol: String) -> Bool { file.watchlist.contains(symbol) }

    func currency(of symbol: String) -> String {
        histories[symbol]?.quote.currency ?? file.instruments[symbol]?.currency ?? "EUR"
    }

    /// Stable color per stock, distinct among the ones you hold.
    func tone(for symbol: String) -> Color {
        if let i = toneIndex[symbol] { return Palette.tones[i % Palette.tones.count] }
        return Palette.tone(for: symbol)
    }

    // MARK: - Loading

    func start() async {
        guard !started else { return }
        started = true
        await refresh()
        autoRefresh = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                await self?.refresh()
            }
        }
    }

    func retry() async {
        await refresh(force: true)
    }

    func refresh(force: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        await loadFX()
        let symbols = allSymbols
        var failed = 0
        for symbol in symbols {
            do {
                let h = try await MarketService.shared.history(symbol, maxAge: force ? 30 : 280)
                apply(h, for: symbol)
            } catch {
                failed += 1
            }
        }
        if !symbols.isEmpty && failed == symbols.count {
            errorMessage = histories.isEmpty
                ? "Couldn't download quotes. Check your connection and try again."
                : "Quotes are out of date: showing the last saved data."
        } else if failed > 0 {
            errorMessage = "Some quotes are out of date."
        } else {
            errorMessage = nil
        }
        if failed < symbols.count { lastUpdated = Date() }
        save()
    }

    func refreshSymbol(_ symbol: String) async {
        if let h = try? await MarketService.shared.history(symbol) {
            apply(h, for: symbol)
            save()
        }
    }

    private func loadFX() async {
        if let table = try? await FXService.shared.table() {
            fx = table
            recompute()
        }
    }

    private func apply(_ h: ChartSeries, for symbol: String) {
        histories[symbol] = h
        file.instruments[symbol] = InstrumentInfo(quote: h.quote)
        recompute()
    }

    // MARK: - Demo portfolio

    /// Picks random stocks and random purchase dates, and uses the real closing price of that day.
    func generateDemo() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
            loadingMessage = ""
        }

        loadingMessage = "Preparing a demo portfolio…"
        await loadFX()

        let picks = Array(DemoPool.us.shuffled().prefix(4)) + Array(DemoPool.eu.shuffled().prefix(3))
        let otherUS = DemoPool.us.filter { !picks.contains($0) }.shuffled()
        let otherEU = DemoPool.eu.filter { !picks.contains($0) }.shuffled()
        let watch = Array(otherUS.prefix(2)) + Array(otherEU.prefix(2))

        var next = PortfolioFile()
        for (i, symbol) in picks.enumerated() {
            loadingMessage = "Downloading real prices… \(i + 1) of \(picks.count)"
            guard let h = try? await MarketService.shared.history(symbol), h.points.count > 120 else { continue }
            histories[symbol] = h
            next.instruments[symbol] = InstrumentInfo(quote: h.quote)
            next.lots += makeDemoLots(symbol: symbol, series: h)
        }

        guard !next.lots.isEmpty else {
            errorMessage = "Couldn't download prices right now. Try again in a minute."
            return
        }

        next.onboarded = true
        next.isDemo = true
        next.watchlist = watch
        file = next
        recompute()
        save()

        loadingMessage = "Almost ready…"
        for symbol in watch {
            if let h = try? await MarketService.shared.history(symbol) { apply(h, for: symbol) }
        }
        lastUpdated = Date()
        save()
    }

    private func makeDemoLots(symbol: String, series h: ChartSeries) -> [Lot] {
        let cal = Calendar.current
        let now = Date()
        let oldest = h.points.first?.date ?? now
        let span = cal.dateComponents([.day], from: oldest, to: now).day ?? 200
        let maxDays = max(70, min(560, span - 5))
        let twoLots = Int.random(in: 0..<10) < 3
        let windows: [ClosedRange<Int>] = twoLots
            ? [min(220, maxDays - 1)...maxDays, 12...150]
            : [40...maxDays]

        var lots: [Lot] = []
        for window in windows {
            let days = Int.random(in: window)
            guard let target = cal.date(byAdding: .day, value: -days, to: now),
                  let point = h.points.first(where: { $0.date >= target }) else { continue }
            let budget = Double.random(in: 1600...6200) * (twoLots ? 0.6 : 1)
            let rate = fx.rate(h.quote.currency, on: point.date)
            let quantity = max(1, (budget * rate / point.close).rounded())
            lots.append(Lot(symbol: symbol, quantity: quantity, price: (point.close * 100).rounded() / 100, date: point.date))
        }
        return lots
    }

    // MARK: - Mutations

    func addLot(symbol: String, info: InstrumentInfo?, quantity: Double, price: Double, date: Date) {
        file.lots.append(Lot(symbol: symbol, quantity: quantity, price: price, date: date))
        if let info, !info.currency.isEmpty { file.instruments[symbol] = info }
        recompute()
        save()
        Task { await refreshSymbol(symbol) }
    }

    func removeLot(_ id: UUID) {
        file.lots.removeAll { $0.id == id }
        recompute()
        save()
    }

    func finishOnboarding() {
        file.onboarded = true
        save()
    }

    func restartTutorial() {
        file.onboarded = false
        save()
    }

    /// Deletes everything and goes back to the tutorial.
    func resetAll() {
        file = PortfolioFile()
        errorMessage = nil
        recompute()
        save()
    }

    func removePosition(_ symbol: String) {
        file.lots.removeAll { $0.symbol == symbol }
        recompute()
        save()
    }

    func toggleWatch(_ symbol: String, info: InstrumentInfo? = nil) {
        if let i = file.watchlist.firstIndex(of: symbol) {
            file.watchlist.remove(at: i)
        } else {
            file.watchlist.append(symbol)
            if let info, file.instruments[symbol] == nil { file.instruments[symbol] = info }
            if histories[symbol] == nil { Task { await refreshSymbol(symbol) } }
        }
        save()
    }

    private func save() { Storage.savePortfolio(file) }

    // MARK: - Calculations

    private func recompute() {
        seriesCache = [:]
        var list: [Position] = []
        let groups = Dictionary(grouping: file.lots, by: \.symbol)

        for (symbol, lots) in groups {
            let quantity = lots.reduce(0) { $0 + $1.quantity }
            guard quantity > 0 else { continue }
            let info = file.instruments[symbol]
            let q = histories[symbol]?.quote
            let ccy = q?.currency ?? info?.currency ?? "EUR"
            let avg = lots.reduce(0) { $0 + $1.quantity * $1.price } / quantity
            let price = q?.price ?? avg
            let previous = q?.previousClose ?? price
            let rateNow = fx.latest(ccy)
            let cost = lots.reduce(0) { $0 + $1.quantity * $1.price / fx.rate(ccy, on: $1.date) }
            let spark = histories[symbol].map { Array($0.points.suffix(23).map(\.close)) } ?? []
            // For a purchase made today, the day's change starts from the price paid.
            let dayChange = lots.reduce(0) { total, lot in
                let base = Calendar.current.isDateInToday(lot.date) ? lot.price : previous
                return total + lot.quantity * (price - base) / rateNow
            }

            list.append(Position(
                symbol: symbol,
                name: companyDisplayName(symbol: symbol, raw: q?.name ?? info?.name ?? symbol),
                exchange: q?.exchange ?? info?.exchange ?? "",
                currency: ccy,
                quantity: quantity,
                avgPrice: avg,
                price: price,
                previousClose: previous,
                value: quantity * price / rateNow,
                cost: cost,
                dayChange: dayChange,
                spark: spark,
                lots: lots.sorted { $0.date < $1.date }
            ))
        }

        let total = list.reduce(0) { $0 + $1.value }
        for i in list.indices { list[i].weight = total > 0 ? list[i].value / total : 0 }
        list.sort { $0.value > $1.value }

        var s = PortfolioSummary()
        s.value = total
        s.cost = list.reduce(0) { $0 + $1.cost }
        s.dayChange = list.reduce(0) { $0 + $1.dayChange }
        s.count = list.count
        s.winners = list.filter { $0.gain > 0 }.count

        toneIndex = Dictionary(uniqueKeysWithValues: list.map(\.symbol).sorted().enumerated().map { ($1, $0) })
        positions = list
        summary = s
    }

    /// Portfolio value and invested capital day by day, in euros.
    func valueSeries(_ range: PortfolioRange) -> [PortfolioPoint] {
        if let cached = seriesCache[range] { return cached }
        guard let firstBuy = firstBuyDate else { return [] }
        let cal = Calendar.current
        let start = cal.startOfDay(for: range.start(firstBuy: firstBuy))

        var closes: [String: [(day: Date, close: Double)]] = [:]
        var daySet = Set<Date>()
        for symbol in heldSymbols {
            guard let h = histories[symbol] else { continue }
            let pts = h.points.map { (day: cal.startOfDay(for: $0.date), close: $0.close) }
            closes[symbol] = pts
            for p in pts where p.day >= start { daySet.insert(p.day) }
        }

        let lots = file.lots.map { lot in
            (lot: lot, day: cal.startOfDay(for: lot.date), ccy: currency(of: lot.symbol))
        }
        let investedByLot = lots.map { $0.lot.quantity * $0.lot.price / fx.rate($0.ccy, on: $0.lot.date) }

        var result: [PortfolioPoint] = []
        for (i, day) in daySet.sorted().enumerated() {
            var value = 0.0, invested = 0.0
            for (k, entry) in lots.enumerated() where entry.day <= day {
                guard let pts = closes[entry.lot.symbol], let close = Self.close(in: pts, onOrBefore: day) else { continue }
                value += entry.lot.quantity * close / fx.rate(entry.ccy, on: day)
                invested += investedByLot[k]
            }
            result.append(PortfolioPoint(id: i, date: day, value: value, invested: invested))
        }
        seriesCache[range] = result
        return result
    }

    private static func close(in pts: [(day: Date, close: Double)], onOrBefore day: Date) -> Double? {
        var lo = 0, hi = pts.count - 1
        var found: Int?
        while lo <= hi {
            let mid = (lo + hi) / 2
            if pts[mid].day <= day { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found.map { pts[$0].close }
    }
}
