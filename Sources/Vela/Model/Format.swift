import Foundation

/// Number, currency and date formatting. Text is English; separators, currency
/// placement and date order follow the Mac's region settings.
enum Fmt {
    static var locale: Locale { .autoupdatingCurrent }

    static func eur(_ v: Double, decimals: Int = 2) -> String {
        v.formatted(.currency(code: "EUR").locale(locale).precision(.fractionLength(decimals)))
    }

    static func signedEUR(_ v: Double) -> String {
        if abs(v) < 0.005 { return eur(0) }
        return (v < 0 ? "−" : "+") + eur(abs(v))
    }

    static func money(_ v: Double, _ currency: String, decimals: Int = 2) -> String {
        let code = currency.isEmpty ? "EUR" : currency
        return v.formatted(.currency(code: code).locale(locale).presentation(.narrow).precision(.fractionLength(decimals)))
    }

    /// A stock price: more decimals below one unit of currency.
    static func price(_ v: Double, _ currency: String) -> String {
        money(v, currency, decimals: abs(v) < 1 ? 4 : 2)
    }

    static func signedMoney(_ v: Double, _ currency: String) -> String {
        if abs(v) < 0.005 { return money(0, currency) }
        return (v < 0 ? "−" : "+") + money(abs(v), currency)
    }

    static func pct(_ v: Double, signed: Bool = true, decimals: Int = 2) -> String {
        let body = abs(v).formatted(.percent.locale(locale).precision(.fractionLength(decimals)))
        if abs(v) < 0.5 * pow(10, -Double(decimals + 2)) { return body }
        if v < 0 { return "−" + body }
        return signed ? "+" + body : body
    }

    static func qty(_ v: Double) -> String {
        v.formatted(.number.locale(locale).precision(.fractionLength(0...4)))
    }

    static func compact(_ v: Double) -> String {
        v.formatted(.number.notation(.compactName).locale(locale).precision(.fractionLength(0...1)))
    }

    static func axis(_ v: Double) -> String {
        if abs(v) >= 100 {
            return v.formatted(.number.locale(locale).precision(.fractionLength(0)))
        }
        return v.formatted(.number.locale(locale).precision(.fractionLength(2)))
    }

    static func day(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    static func dayShort(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    static func monthYear(_ d: Date) -> String {
        d.formatted(.dateTime.month(.abbreviated).year(.twoDigits).locale(locale))
    }

    static func time(_ d: Date) -> String {
        d.formatted(.dateTime.hour().minute().locale(locale))
    }

    static func weekdayDay(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).day().locale(locale))
    }

    static func dayTime(_ d: Date) -> String {
        d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(locale))
    }
}
