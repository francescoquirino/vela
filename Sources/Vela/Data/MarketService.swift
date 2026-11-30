import Foundation

enum MarketError: LocalizedError {
    case rateLimited
    case http(Int)
    case noData

    var errorDescription: String? {
        switch self {
        case .rateLimited: "Yahoo Finance is rate-limiting requests. Try again in a minute."
        case .http(let code): "The data server returned an error (\(code))."
        case .noData: "No data available for this symbol."
        }
    }
}

/// Prices from Yahoo Finance. Requests are spaced out and cached,
/// so the app stays light and works offline with the last known data.
actor MarketService {
    static let shared = MarketService()

    private let session: URLSession
    private var memory: [String: ChartSeries] = [:]
    private var inflight: [String: Task<ChartSeries, Error>] = [:]
    private var searchCache: [String: [SearchResult]] = [:]
    private var nextSlot = Date.distantPast
    private var coolDownUntil = Date.distantPast

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    nonisolated static func cachedHistory(_ symbol: String) -> ChartSeries? {
        Storage.loadCache(cacheKey(symbol, "2y", "1d"), as: ChartSeries.self)
    }

    /// Two years of daily history: the basis for portfolio value, sparklines and the day's change.
    func history(_ symbol: String, maxAge: TimeInterval = 280) async throws -> ChartSeries {
        try await series(symbol, range: "2y", interval: "1d", maxAge: maxAge)
    }

    func series(_ symbol: String, range: ChartRange) async throws -> ChartSeries {
        let r = range.request
        return try await series(symbol, range: r.range, interval: r.interval, maxAge: range.maxAge)
    }

    func search(_ query: String) async throws -> [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let cacheKey = q.lowercased()
        if let hit = searchCache[cacheKey] { return hit }

        var comps = URLComponents(string: "https://query2.finance.yahoo.com/v1/finance/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "quotesCount", value: "15"),
            URLQueryItem(name: "newsCount", value: "0"),
            URLQueryItem(name: "listsCount", value: "0"),
        ]
        let data = try await get(comps.url!)
        let decoded = try JSONDecoder().decode(YSearch.self, from: data)
        let all: [SearchResult] = (decoded.quotes ?? []).compactMap { item in
            guard let symbol = item.symbol, let type = item.quoteType, type == "EQUITY" || type == "ETF" else {
                return nil
            }
            return SearchResult(
                symbol: symbol,
                name: companyDisplayName(symbol: symbol, raw: item.longname ?? item.shortname ?? symbol),
                exchange: Self.exchangeName(item.exchDisp ?? item.exchange ?? ""),
                kind: type == "ETF" ? "ETF" : "Stock"
            )
        }
        // German regional exchanges repeat the same stock several times: hide them.
        let regional: Set<String> = ["SG", "MU", "HM", "BE", "DU", "HA", "F"]
        let primary = all.filter { r in
            guard let dot = r.symbol.lastIndex(of: ".") else { return true }
            return !regional.contains(String(r.symbol[r.symbol.index(after: dot)...]))
        }
        let results = primary.isEmpty ? all : primary
        searchCache[cacheKey] = results
        return results
    }

    // MARK: - Cache and networking

    private static func cacheKey(_ s: String, _ r: String, _ i: String) -> String { "\(s)_\(r)_\(i)" }

    private func series(_ symbol: String, range: String, interval: String, maxAge: TimeInterval) async throws -> ChartSeries {
        let key = Self.cacheKey(symbol, range, interval)
        if memory[key] == nil, let disk = Storage.loadCache(key, as: ChartSeries.self) {
            memory[key] = disk
        }
        if let cached = memory[key], Date().timeIntervalSince(cached.fetchedAt) < maxAge {
            return cached
        }
        if let running = inflight[key] {
            return try await running.value
        }

        let task = Task { try await self.download(symbol: symbol, range: range, interval: interval) }
        inflight[key] = task
        defer { inflight[key] = nil }
        do {
            let fresh = try await task.value
            memory[key] = fresh
            Storage.saveCache(fresh, key: key)
            return fresh
        } catch {
            if let stale = memory[key] { return stale }
            throw error
        }
    }

    private func waitForSlot() async throws {
        if Date() < coolDownUntil { throw MarketError.rateLimited }
        let now = Date()
        let slot = max(now, nextSlot)
        nextSlot = slot.addingTimeInterval(0.45)
        let delay = slot.timeIntervalSince(now)
        if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
    }

    private func get(_ url: URL) async throws -> Data {
        try await waitForSlot()
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 429 {
            coolDownUntil = Date().addingTimeInterval(45)
            throw MarketError.rateLimited
        }
        guard (200..<300).contains(code) else { throw MarketError.http(code) }
        return data
    }

    private func download(symbol: String, range: String, interval: String) async throws -> ChartSeries {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: allowed) ?? symbol
        var comps = URLComponents(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)")!
        comps.queryItems = [
            URLQueryItem(name: "range", value: range),
            URLQueryItem(name: "interval", value: interval),
            URLQueryItem(name: "includePrePost", value: "false"),
        ]
        let data = try await get(comps.url!)
        let envelope = try JSONDecoder().decode(YChartEnvelope.self, from: data)
        guard let result = envelope.chart.result?.first else { throw MarketError.noData }
        let intraday = interval.hasSuffix("m") || interval.hasSuffix("h")
        return try Self.makeSeries(result, intraday: intraday)
    }

    private static func makeSeries(_ r: YChartResult, intraday: Bool) throws -> ChartSeries {
        let m = r.meta
        var factor = 1.0
        var currency = m.currency ?? "USD"
        switch currency {
        case "GBp", "GBX": factor = 0.01; currency = "GBP"
        case "ZAc": factor = 0.01; currency = "ZAR"
        case "ILA": factor = 0.01; currency = "ILS"
        default: break
        }

        let stamps = r.timestamp ?? []
        let closes = r.indicators.quote?.first?.close ?? []
        var points: [PricePoint] = []
        points.reserveCapacity(stamps.count)
        for (i, t) in stamps.enumerated() where i < closes.count {
            if let c = closes[i], c > 0 {
                points.append(PricePoint(date: Date(timeIntervalSince1970: t), close: c * factor))
            }
        }

        guard let price = m.regularMarketPrice.map({ $0 * factor }) ?? points.last?.close else {
            throw MarketError.noData
        }
        let marketTime = m.regularMarketTime.map { Date(timeIntervalSince1970: $0) } ?? points.last?.date ?? Date()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: m.exchangeTimezoneName ?? "") ?? .current

        var previous: Double
        if intraday {
            if let p = points.last(where: { $0.date < marketTime && !cal.isDate($0.date, inSameDayAs: marketTime) }) {
                previous = p.close
            } else {
                previous = (m.previousClose ?? m.chartPreviousClose).map { $0 * factor } ?? points.first?.close ?? price
            }
        } else if let last = points.last, cal.isDate(last.date, inSameDayAs: marketTime) {
            points[points.count - 1] = PricePoint(date: last.date, close: price)
            previous = points.count >= 2 ? points[points.count - 2].close : price
        } else {
            previous = points.last?.close ?? price
            points.append(PricePoint(date: marketTime, close: price))
        }

        let quote = Quote(
            symbol: m.symbol,
            name: cleanCompanyName(m.longName ?? m.shortName ?? m.symbol),
            exchange: exchangeName(m.fullExchangeName ?? m.exchangeName ?? ""),
            currency: currency,
            price: price,
            previousClose: previous,
            dayHigh: m.regularMarketDayHigh.map { $0 * factor },
            dayLow: m.regularMarketDayLow.map { $0 * factor },
            yearHigh: m.fiftyTwoWeekHigh.map { $0 * factor },
            yearLow: m.fiftyTwoWeekLow.map { $0 * factor },
            volume: m.regularMarketVolume,
            marketTime: marketTime
        )
        return ChartSeries(quote: quote, points: points, fetchedAt: Date())
    }

    static func exchangeName(_ raw: String) -> String {
        switch raw {
        case "XETRA": "Xetra"
        case "NasdaqGS", "NasdaqGM", "NasdaqCM", "NMS": "Nasdaq"
        case "NYQ": "NYSE"
        default: raw
        }
    }
}

// MARK: - Yahoo response format

private struct YChartEnvelope: Decodable { let chart: YChartBody }
private struct YChartBody: Decodable { let result: [YChartResult]? }
private struct YChartResult: Decodable {
    let meta: YMeta
    let timestamp: [Double]?
    let indicators: YIndicators
}
private struct YMeta: Decodable {
    let symbol: String
    let currency: String?
    let exchangeName: String?
    let fullExchangeName: String?
    let exchangeTimezoneName: String?
    let regularMarketTime: Double?
    let regularMarketPrice: Double?
    let previousClose: Double?
    let chartPreviousClose: Double?
    let regularMarketDayHigh: Double?
    let regularMarketDayLow: Double?
    let fiftyTwoWeekHigh: Double?
    let fiftyTwoWeekLow: Double?
    let regularMarketVolume: Double?
    let longName: String?
    let shortName: String?
}
private struct YIndicators: Decodable { let quote: [YQuoteBlock]? }
private struct YQuoteBlock: Decodable { let close: [Double?]? }
private struct YSearch: Decodable { let quotes: [YSearchItem]? }
private struct YSearchItem: Decodable {
    let symbol: String?
    let shortname: String?
    let longname: String?
    let quoteType: String?
    let exchDisp: String?
    let exchange: String?
}
