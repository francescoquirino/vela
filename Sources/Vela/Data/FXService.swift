import Foundation

/// Official ECB exchange rates (units of currency per €1), day by day.
struct FXTable: Codable {
    var days: [Date] = []
    var rates: [String: [Double]] = [:]

    func rate(_ currency: String, on date: Date) -> Double {
        guard currency != "EUR", let series = rates[currency], !series.isEmpty, !days.isEmpty else { return 1 }
        var lo = 0, hi = days.count - 1, found = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if days[mid] <= date { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return series[min(found, series.count - 1)]
    }

    func latest(_ currency: String) -> Double {
        guard currency != "EUR", let v = rates[currency]?.last else { return 1 }
        return v
    }

    var lastDay: Date? { days.last }
}

private struct CachedFX: Codable {
    let table: FXTable
    let fetchedAt: Date
}

private struct FrankfurterSeries: Decodable {
    let rates: [String: [String: Double]]
}

actor FXService {
    static let shared = FXService()
    static let currencies = ["USD", "GBP", "CHF", "JPY", "CAD", "SEK", "NOK", "DKK", "HKD", "AUD"]

    private var cached: CachedFX? = Storage.loadCache("fx", as: CachedFX.self)

    nonisolated static func cachedTable() -> FXTable? {
        Storage.loadCache("fx", as: CachedFX.self)?.table
    }

    func table() async throws -> FXTable {
        if let cached, Date().timeIntervalSince(cached.fetchedAt) < 6 * 3600 { return cached.table }

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.dateFormat = "yyyy-MM-dd"
        let start = Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? Date()
        let symbols = Self.currencies.joined(separator: ",")
        let url = URL(string: "https://api.frankfurter.dev/v1/\(fmt.string(from: start))..?base=EUR&symbols=\(symbols)")!

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MarketError.noData }
            let decoded = try JSONDecoder().decode(FrankfurterSeries.self, from: data)
            var table = FXTable()
            var last: [String: Double] = [:]
            for key in decoded.rates.keys.sorted() {
                guard let day = fmt.date(from: key) else { continue }
                let row = decoded.rates[key] ?? [:]
                table.days.append(day)
                for c in Self.currencies {
                    let v = row[c] ?? last[c] ?? 1
                    last[c] = v
                    table.rates[c, default: []].append(v)
                }
            }
            guard !table.days.isEmpty else { throw MarketError.noData }
            let entry = CachedFX(table: table, fetchedAt: Date())
            cached = entry
            Storage.saveCache(entry, key: "fx")
            return table
        } catch {
            if let cached { return cached.table }
            throw error
        }
    }
}
