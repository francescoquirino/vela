import AppKit
import Observation

struct LogoImage {
    let image: NSImage
    /// true: the logo fills the whole circle. false: it sits on a white disc.
    let fullBleed: Bool
}

/// Company logos, loaded once and kept in memory for the whole app.
@MainActor
@Observable
final class LogoStore {
    static let shared = LogoStore()

    private(set) var logos: [String: LogoImage] = [:]
    @ObservationIgnored private var requested = Set<String>()

    func ensure(_ symbol: String) {
        guard !symbol.isEmpty, !requested.contains(symbol) else { return }
        requested.insert(symbol)
        Task {
            guard let result = await LogoFetcher.load(symbol), let image = NSImage(data: result.data) else { return }
            logos[symbol] = LogoImage(image: image, fullBleed: result.fullBleed)
        }
    }
}

/// Sources: Elbstream (512 px, full-bleed) → Financial Modeling Prep (small, on a white disc).
/// Everything is cached on disk; symbols without a logo are retried after a week.
enum LogoFetcher {
    struct Result: Sendable {
        let data: Data
        let fullBleed: Bool
    }

    private static let folder: URL = {
        let url = Storage.folder.appendingPathComponent("Logos", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func load(_ symbol: String) async -> Result? {
        let safe = symbol.map { $0.isLetter || $0.isNumber || $0 == "-" ? String($0) : "_" }.joined()
        let full = folder.appendingPathComponent("\(safe).full.png")
        let inset = folder.appendingPathComponent("\(safe).inset.png")
        let missing = folder.appendingPathComponent("\(safe).none")

        if let data = try? Data(contentsOf: full) { return Result(data: data, fullBleed: true) }
        if let data = try? Data(contentsOf: inset) { return Result(data: data, fullBleed: false) }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: missing.path),
           let date = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(date) < 7 * 86_400 {
            return nil
        }

        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: allowed) ?? symbol

        if let data = await download("https://api.elbstream.com/logos/symbol/\(encoded)?format=png&size=512") {
            try? data.write(to: full, options: .atomic)
            return Result(data: data, fullBleed: true)
        }
        if let data = await download("https://financialmodelingprep.com/image-stock/\(encoded).png") {
            try? data.write(to: inset, options: .atomic)
            return Result(data: data, fullBleed: false)
        }
        try? Data().write(to: missing, options: .atomic)
        return nil
    }

    private static func download(_ address: String) async -> Data? {
        guard let url = URL(string: address) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("image") == true,
              data.count > 200,
              NSImage(data: data) != nil
        else { return nil }
        return data
    }
}
