import Foundation

enum RateError: LocalizedError {
    case badResponse, incomplete
    var errorDescription: String? {
        switch self {
        case .badResponse: "匯率服務回應異常"
        case .incomplete: "匯率資料不完整"
        }
    }
}

/// 解析 API 回應。格式或數值不合理就丟出錯誤，絕不以假資料替代。
enum RateParser {
    static func clean(_ raw: [String: Double]) throws -> [String: Decimal] {
        var out: [String: Decimal] = [:]
        for (code, value) in raw where value.isFinite && value > 0 {
            if let decimal = Decimal(shortest: value) { out[code.uppercased()] = decimal }
        }
        guard out.count >= 30, out["TWD"] != nil, out["EUR"] != nil else { throw RateError.incomplete }
        out["USD"] = 1
        return out
    }

    static func exchangeRateAPI(_ data: Data) throws -> RateSnapshot {
        struct Response: Decodable {
            let result: String
            let base_code: String
            let time_last_update_unix: Double
            let rates: [String: Double]
        }
        let r = try JSONDecoder().decode(Response.self, from: data)
        guard r.result == "success", r.base_code == "USD", r.time_last_update_unix > 0 else { throw RateError.badResponse }
        return RateSnapshot(rates: try clean(r.rates), updated: Date(timeIntervalSince1970: r.time_last_update_unix),
                            source: "ExchangeRate-API", sourceURL: URL(string: "https://www.exchangerate-api.com")!)
    }

    static func currencyAPI(_ data: Data) throws -> RateSnapshot {
        struct Response: Decodable {
            let date: String
            let usd: [String: Double]
        }
        let r = try JSONDecoder().decode(Response.self, from: data)
        guard let date = DayFormat.date(r.date) else { throw RateError.badResponse }
        return RateSnapshot(rates: try clean(r.usd), updated: date, dateOnly: true,
                            source: "Currency-API", sourceURL: URL(string: "https://github.com/fawazahmed0/exchange-api")!)
    }

    static func history(_ data: Data) throws -> [String: [String: Double]] {
        struct Row: Decodable {
            let date: String
            let base: String
            let quote: String
            let rate: Double
        }
        var out: [String: [String: Double]] = [:]
        for row in try JSONDecoder().decode([Row].self, from: data) where row.base == "USD" && row.rate > 0 {
            out[row.date, default: [:]][row.quote] = row.rate
        }
        return out
    }
}

/// 以上來源皆不需要 API 金鑰，App 內沒有任何機密資訊，也不傳送使用者資料。
struct RateService {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    private static let sources: [(String, (Data) throws -> RateSnapshot)] = [
        ("https://open.er-api.com/v6/latest/USD", RateParser.exchangeRateAPI),
        ("https://latest.currency-api.pages.dev/v1/currencies/usd.min.json", RateParser.currencyAPI),
        ("https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json", RateParser.currencyAPI),
    ]

    private func get(_ address: String) async throws -> Data {
        guard let url = URL(string: address) else { throw RateError.badResponse }
        let (data, response) = try await Self.session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw RateError.badResponse }
        return data
    }

    func latest() async throws -> RateSnapshot {
        var failure: Error = RateError.badResponse
        for (address, parse) in Self.sources {
            do { return try parse(try await get(address)) } catch { failure = error }
        }
        throw failure
    }

    func history(codes: Set<String>) async throws -> RateHistory {
        let wanted = codes.subtracting(["USD"]).sorted()
        let from = DayFormat.string(Date.now.addingTimeInterval(-372 * 86_400))
        func address(_ quotes: String) -> String {
            "https://api.frankfurter.dev/v2/rates?base=USD&quotes=\(quotes)&from=\(from)"
        }
        var rows: [String: [String: Double]] = [:]
        if let data = try? await get(address(wanted.joined(separator: ","))), let all = try? RateParser.history(data) {
            rows = all
        } else {
            // 其中一種貨幣不支援時逐一取得，讓其他貨幣仍有走勢
            for code in wanted {
                guard let data = try? await get(address(code)), let part = try? RateParser.history(data) else { continue }
                rows.merge(part) { $0.merging($1) { _, new in new } }
            }
        }
        guard !rows.isEmpty else { throw RateError.incomplete }
        return RateHistory(day: DayFormat.string(.now), codes: codes, rows: rows)
    }
}
