import Foundation

// MARK: - Persisted data

struct Lot: Codable, Identifiable, Hashable {
    var id = UUID()
    var symbol: String
    var quantity: Double
    /// Price per share in the instrument's currency.
    var price: Double
    var date: Date
}

struct InstrumentInfo: Codable, Hashable {
    var symbol: String
    var name: String
    var exchange: String
    var currency: String
}

extension InstrumentInfo {
    init(quote q: Quote) {
        self.init(symbol: q.symbol, name: q.displayName, exchange: q.exchange, currency: q.currency)
    }
}

struct PortfolioFile: Codable {
    var lots: [Lot] = []
    var watchlist: [String] = []
    var instruments: [String: InstrumentInfo] = [:]
    /// Welcome tutorial completed.
    var onboarded = false
    /// Randomly generated portfolio for trying the app.
    var isDemo = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lots = try c.decodeIfPresent([Lot].self, forKey: .lots) ?? []
        watchlist = try c.decodeIfPresent([String].self, forKey: .watchlist) ?? []
        instruments = try c.decodeIfPresent([String: InstrumentInfo].self, forKey: .instruments) ?? [:]
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        isDemo = try c.decodeIfPresent(Bool.self, forKey: .isDemo) ?? false
    }
}

// MARK: - Market data

struct PricePoint: Codable, Hashable {
    let date: Date
    let close: Double
}

struct Quote: Codable, Hashable {
    let symbol: String
    let name: String
    let exchange: String
    let currency: String
    let price: Double
    let previousClose: Double
    let dayHigh: Double?
    let dayLow: Double?
    let yearHigh: Double?
    let yearLow: Double?
    let volume: Double?
    let marketTime: Date

    var change: Double { price - previousClose }
    var changePct: Double { previousClose > 0 ? price / previousClose - 1 : 0 }
    var displayName: String { companyDisplayName(symbol: symbol, raw: name) }
}

struct ChartSeries: Codable {
    let quote: Quote
    let points: [PricePoint]
    let fetchedAt: Date
}

struct SearchResult: Codable, Hashable, Identifiable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let exchange: String
    let kind: String
}

enum ChartRange: String, CaseIterable, Identifiable {
    case day, week, month, sixMonths, year, fiveYears
    var id: Self { self }

    var label: String {
        switch self {
        case .day: "1D"
        case .week: "1W"
        case .month: "1M"
        case .sixMonths: "6M"
        case .year: "1Y"
        case .fiveYears: "5Y"
        }
    }

    var phrase: String {
        switch self {
        case .day: "today"
        case .week: "in the past week"
        case .month: "in the past month"
        case .sixMonths: "in the past 6 months"
        case .year: "in the past year"
        case .fiveYears: "in the past 5 years"
        }
    }

    var request: (range: String, interval: String) {
        switch self {
        case .day: ("1d", "5m")
        case .week: ("5d", "30m")
        case .month: ("1mo", "1d")
        case .sixMonths: ("6mo", "1d")
        case .year: ("1y", "1d")
        case .fiveYears: ("5y", "1wk")
        }
    }

    var maxAge: TimeInterval {
        switch self {
        case .day: 60
        case .week: 300
        default: 900
        }
    }
}

enum PortfolioRange: String, CaseIterable, Identifiable {
    case month, threeMonths, sixMonths, year, all
    var id: Self { self }

    var label: String {
        switch self {
        case .month: "1M"
        case .threeMonths: "3M"
        case .sixMonths: "6M"
        case .year: "1Y"
        case .all: "All"
        }
    }

    var phrase: String {
        switch self {
        case .month: "in the past month"
        case .threeMonths: "in the past 3 months"
        case .sixMonths: "in the past 6 months"
        case .year: "in the past year"
        case .all: "since your first purchase"
        }
    }

    var isShort: Bool { self == .month || self == .threeMonths }

    func start(firstBuy: Date, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let d: Date
        switch self {
        case .month: d = cal.date(byAdding: .month, value: -1, to: now) ?? now
        case .threeMonths: d = cal.date(byAdding: .month, value: -3, to: now) ?? now
        case .sixMonths: d = cal.date(byAdding: .month, value: -6, to: now) ?? now
        case .year: d = cal.date(byAdding: .year, value: -1, to: now) ?? now
        case .all: d = firstBuy
        }
        return max(d, firstBuy)
    }
}

// MARK: - Computed values

struct Position: Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let name: String
    let exchange: String
    let currency: String
    let quantity: Double
    /// Average cost per share, in the instrument's currency.
    let avgPrice: Double
    let price: Double
    let previousClose: Double
    /// Values in euros.
    let value: Double
    let cost: Double
    let dayChange: Double
    let spark: [Double]
    let lots: [Lot]
    var weight: Double = 0

    var gain: Double { value - cost }
    var gainPct: Double { cost > 0 ? gain / cost : 0 }
    var dayChangePct: Double { previousClose > 0 ? price / previousClose - 1 : 0 }
}

struct PortfolioSummary {
    var value: Double = 0
    var cost: Double = 0
    var dayChange: Double = 0
    var count = 0
    var winners = 0

    var gain: Double { value - cost }
    var gainPct: Double { cost > 0 ? gain / cost : 0 }
    var dayChangePct: Double {
        let previous = value - dayChange
        return previous > 0 ? dayChange / previous : 0
    }
}

struct PortfolioPoint: Identifiable, Hashable {
    let id: Int
    let date: Date
    let value: Double
    let invested: Double
    var gain: Double { value - invested }
}

enum PositionSort: String, CaseIterable, Identifiable {
    case value, gain, today, name
    var id: Self { self }

    var label: String {
        switch self {
        case .value: "Value"
        case .gain: "Return"
        case .today: "Today"
        case .name: "Name"
        }
    }

    func apply(_ items: [Position]) -> [Position] {
        switch self {
        case .value: items.sorted { $0.value > $1.value }
        case .gain: items.sorted { $0.gainPct > $1.gainPct }
        case .today: items.sorted { $0.dayChangePct > $1.dayChangePct }
        case .name: items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}

// MARK: - Utilities

func uniqueSymbols(_ items: [String]) -> [String] {
    var seen = Set<String>()
    return items.filter { seen.insert($0).inserted }
}

/// "ASML Holding N.V." → "ASML", "Apple Inc." → "Apple".
func cleanCompanyName(_ raw: String) -> String {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("The ") { s.removeFirst(4) }
    if let dash = s.range(of: " - ") { s = String(s[..<dash.lowerBound]) }
    let suffixes = [
        ", Inc.", " Inc.", " Inc", " Incorporated", " Corporation", " Corp.", " Corp",
        " N.V.", " NV", " S.p.A.", " S.p.A", " SpA", " S.A.", " SA", " SE", " AG", " plc", " PLC",
        " Holdings", " Holding", " Ltd.", " Ltd", " Company", " Co.", ",",
    ]
    var changed = true
    while changed {
        changed = false
        for suffix in suffixes where s.hasSuffix(suffix) && s.count > suffix.count + 1 {
            s = String(s.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            changed = true
        }
        while s.hasSuffix("&") || s.hasSuffix(" ") {
            s.removeLast()
            changed = true
        }
    }
    return s
}

/// Short, recognizable names for the most common stocks.
private let knownNames: [String: String] = [
    "JPM": "JPMorgan Chase", "MC.PA": "LVMH", "GOOGL": "Alphabet", "GOOG": "Alphabet",
    "META": "Meta", "KO": "Coca-Cola", "NKE": "Nike", "V": "Visa", "NVDA": "NVIDIA",
    "STLAM.MI": "Stellantis", "ASML.AS": "ASML", "ASML": "ASML", "ISP.MI": "Intesa Sanpaolo",
    "UCG.MI": "UniCredit", "ENEL.MI": "Enel", "ENI.MI": "Eni", "RACE.MI": "Ferrari", "RACE": "Ferrari",
    "SAP.DE": "SAP", "AMZN": "Amazon", "MSFT": "Microsoft", "AAPL": "Apple", "TSLA": "Tesla", "NFLX": "Netflix",
]

func companyDisplayName(symbol: String, raw: String) -> String {
    knownNames[symbol] ?? cleanCompanyName(raw)
}
