import Foundation

/// The instructions Vela gives the AI, plus the portfolio data when the user allows it.
@MainActor
enum AIPrompt {
    static func system(
        useInstructions: Bool,
        sharePortfolio: Bool,
        customInstructions: String,
        portfolio: PortfolioStore
    ) -> String {
        var parts: [String] = []

        if useInstructions {
            parts.append("""
            You are the assistant inside Vela, a Mac app people use to track their portfolio of stocks and ETFs.
            Reply in the language the user writes in. Be clear, friendly and concise. When it helps, use bullet lists and **bold**; avoid tables.
            Explain numbers in plain words: value, gain, return, today's change, the weight of each holding, currency exposure.
            Do not give personalized investment advice (what to buy or sell, when, or how much). Offer information, explanations and things to consider, and for important decisions remind the user that a licensed advisor is the right person to talk to.
            Prices come from Yahoo Finance and exchange rates from the ECB, and both can be delayed. Never invent data: if you are missing a piece of information, say so.
            Today is \(Fmt.day(Date())).
            """)
        }

        if sharePortfolio {
            parts.append(portfolioSection(portfolio))
        } else if useInstructions {
            parts.append("The user has not shared their portfolio data. If they ask about their own numbers, explain that they can turn on sharing in Vela's AI settings.")
        }

        let custom = customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            parts.append("## Instructions from the user\n\(custom)")
        }

        return parts.joined(separator: "\n\n")
    }

    private static func portfolioSection(_ store: PortfolioStore) -> String {
        let s = store.summary
        var lines: [String] = []
        let updated = store.lastUpdated.map { "\(Fmt.day($0)) at \(Fmt.time($0))" } ?? "just now"
        lines.append("## The user's portfolio")
        lines.append("Data from Vela, updated \(updated). Values are in euros at ECB rates; prices are in each stock's own currency.")

        if store.positions.isEmpty {
            lines.append("The portfolio is empty: the user has not added any stocks yet.")
        } else {
            lines.append("- Total value: \(Fmt.eur(s.value)) · invested capital: \(Fmt.eur(s.cost))")
            lines.append("- Total gain: \(Fmt.signedEUR(s.gain)) (\(Fmt.pct(s.gainPct))) · today: \(Fmt.signedEUR(s.dayChange)) (\(Fmt.pct(s.dayChangePct)))")
            lines.append("- Holdings: \(s.count), of which \(s.winners) in profit")
            if store.isDemo { lines.append("- Note: this is a DEMO portfolio with randomly picked stocks and dates.") }
            lines.append("")
            lines.append("Holdings:")
            for p in store.positions {
                let first = p.lots.first.map { Fmt.day($0.date) } ?? "—"
                lines.append("- \(p.name) (\(p.symbol), \(p.exchange), \(p.currency)): \(Fmt.qty(p.quantity)) shares · average price \(Fmt.price(p.avgPrice, p.currency)) · current price \(Fmt.price(p.price, p.currency)) · value \(Fmt.eur(p.value)) · gain \(Fmt.signedEUR(p.gain)) (\(Fmt.pct(p.gainPct))) · today \(Fmt.pct(p.dayChangePct)) · weight \(Fmt.pct(p.weight, signed: false, decimals: 1)) · first purchase \(first) · recorded purchases: \(p.lots.count)")
            }
            let byCurrency = Dictionary(grouping: store.positions, by: \.currency)
                .map { ($0.key, $0.value.reduce(0) { $0 + $1.value }) }
                .sorted { $0.1 > $1.1 }
            if s.value > 0 {
                let exposure = byCurrency.map { "\($0.0) \(Fmt.pct($0.1 / s.value, signed: false, decimals: 0))" }.joined(separator: ", ")
                lines.append("")
                lines.append("Currency exposure: \(exposure).")
            }
        }

        let watched = store.watchlist.compactMap { symbol -> String? in
            guard let q = store.histories[symbol]?.quote else { return store.info(symbol).map { "\($0.name) (\(symbol))" } }
            return "\(q.displayName) (\(symbol)) \(Fmt.price(q.price, q.currency)), today \(Fmt.pct(q.changePct))"
        }
        if !watched.isEmpty {
            lines.append("")
            lines.append("Watchlist (not owned): " + watched.joined(separator: "; ") + ".")
        }
        return lines.joined(separator: "\n")
    }
}
