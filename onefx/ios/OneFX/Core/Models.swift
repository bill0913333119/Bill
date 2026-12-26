import Foundation

struct RateSnapshot: Codable, Equatable {
    /// 1 USD = 多少該貨幣
    var rates: [String: Decimal]
    /// 資料提供者公布的更新時間
    var updated: Date
    var dateOnly = false
    var source: String
    var sourceURL: URL

    var updatedText: String {
        DayFormat.status(updated, timed: !dateOnly)
    }
}

struct RateHistory: Codable, Equatable {
    /// 取得資料的日期（yyyy-MM-dd）
    var day: String
    var codes: Set<String>
    /// 日期 → 貨幣 → 1 USD = 多少該貨幣。走勢僅供繪圖，使用 Double。
    var rows: [String: [String: Double]]

    struct Point: Identifiable, Equatable {
        let date: Date
        let value: Double
        var id: Date { date }
    }

    /// 1 code = ? base
    func series(_ code: String, base: String, days: Int, now: Date = .now) -> [Point] {
        let from = DayFormat.string(now.addingTimeInterval(-Double(days) * 86_400))
        return rows.keys.filter { $0 >= from }.sorted().compactMap { day in
            guard let row = rows[day], let date = DayFormat.date(day),
                  let c = code == "USD" ? 1 : row[code],
                  let b = base == "USD" ? 1 : row[base], c > 0 else { return nil }
            return Point(date: date, value: b / c)
        }
    }

    static func change(_ points: [Point]) -> Double? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        return (last.value / first.value - 1) * 100
    }
}

enum DayFormat {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    /// 固定 24 小時制，避免 00:02 在 12 小時制裝置上顯示成 12:02
    static func status(_ date: Date, timed: Bool, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = timed ? "M/d HH:mm" : "M/d"
        return f.string(from: date)
    }
    static func string(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ text: String) -> Date? { formatter.date(from: text) }
}

struct RateAlert: Codable, Identifiable, Equatable {
    enum Direction: String, Codable { case atLeast, atMost }
    var id = UUID()
    var from: String
    var to: String
    var direction: Direction
    var target: Decimal
    var triggeredAt: Date?

    func isHit(_ rate: Decimal) -> Bool {
        triggeredAt == nil && (direction == .atLeast ? rate >= target : rate <= target)
    }
}

enum Appearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "跟隨系統"
        case .light: "淺色"
        case .dark: "深色"
        }
    }
}

struct Preferences: Codable, Equatable {
    static let defaultCodes = ["TWD", "USD", "JPY", "CNY", "SGD", "EUR"]

    var codes = Preferences.defaultCodes
    /// 目前選取（綠框）的貨幣
    var active = "TWD"
    /// 實際輸入金額的貨幣；只是點選其他貨幣時不變動，避免來回捨入造成誤差
    var anchor = "TWD"
    var calculator = Calculator(expression: "10000", fresh: true)
    var favorites = Preferences.defaultCodes + ["HKD", "KRW"]
    var places = 2
    var appearance = Appearance.system
    var mode = RateMode.market
    var custom: [String: Decimal] = [:]
    var bank: [String: BankQuote] = [:]
    var bankUpdated: Date?
    var fee = FeeSettings()
    var alerts: [RateAlert] = []
    var trendCode = "USD"
    var trendDays = 30
}
