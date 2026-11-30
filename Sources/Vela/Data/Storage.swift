import Foundation

/// Local storage in ~/Library/Application Support/Vela.
enum Storage {
    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("Vela", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: url.appendingPathComponent("Cache", isDirectory: true),
            withIntermediateDirectories: true
        )
        return url
    }()

    private static var portfolioURL: URL { folder.appendingPathComponent("portfolio.json") }

    static func loadPortfolio() -> PortfolioFile? { load(PortfolioFile.self, from: portfolioURL) }
    static func savePortfolio(_ file: PortfolioFile) { save(file, to: portfolioURL) }

    static func loadCache<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        load(type, from: cacheURL(key))
    }

    static func saveCache<T: Encodable>(_ value: T, key: String) {
        save(value, to: cacheURL(key))
    }

    private static func cacheURL(_ key: String) -> URL {
        let safe = key.map { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" ? String($0) : "~" }.joined()
        return folder
            .appendingPathComponent("Cache", isDirectory: true)
            .appendingPathComponent(safe + ".json")
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
