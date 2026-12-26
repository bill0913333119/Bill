import Foundation

enum RateMode: String, Codable, CaseIterable, Identifiable {
    case market, buy, sell
    var id: String { rawValue }
    var title: String {
        switch self {
        case .market: "市場"
        case .buy: "買入"
        case .sell: "賣出"
        }
    }
    var longTitle: String {
        switch self {
        case .market: "市場參考"
        case .buy: "銀行買入"
        case .sell: "銀行賣出"
        }
    }
}

/// 1 外幣 = 多少新台幣
struct BankQuote: Codable, Equatable {
    var buy: Decimal?
    var sell: Decimal?
    var isEmpty: Bool { buy == nil && sell == nil }
}

struct FeeSettings: Codable, Equatable {
    var enabled = false
    var percent: Decimal = 0
    /// 每筆固定手續費（新台幣）
    var fixedTWD: Decimal = 0
    var spread: Decimal = 0
}

/// 純計算、無副作用；與網頁版 core.js 使用同一組驗證向量。
struct Converter {
    /// 1 USD = 多少該貨幣
    var rates: [String: Decimal]
    var mode: RateMode = .market
    var bank: [String: BankQuote] = [:]
    /// 1 外幣 = 多少新台幣，優先於其他匯率
    var custom: [String: Decimal] = [:]

    private struct Quote {
        let num: Decimal
        let den: Decimal
        let isMarket: Bool
    }

    /// 以分數保存 1 單位貨幣的台幣價值，讓整個換算只做一次除法
    private func quote(_ code: String) -> Quote? {
        if code != "TWD", let value = custom[code] { return Quote(num: value, den: 1, isMarket: false) }
        if mode != .market {
            if code == "TWD" { return Quote(num: 1, den: 1, isMarket: false) }
            guard let value = mode == .buy ? bank[code]?.buy : bank[code]?.sell else { return nil }
            return Quote(num: value, den: 1, isMarket: false)
        }
        guard let rate = rates[code], let twd = rates["TWD"], rate > 0, twd > 0 else { return nil }
        return Quote(num: twd, den: rate, isMarket: true)
    }

    func convert(_ amount: Decimal, from: String, to: String) -> Decimal? {
        if from == to { return amount }
        guard let a = quote(from), let b = quote(to) else { return nil }
        let result = a.isMarket && b.isMarket
            ? amount * b.den / a.den
            : amount * a.num * b.den / (a.den * b.num)
        return result.isNaN ? nil : result
    }

    func rate(from: String, to: String) -> Decimal? { convert(1, from: from, to: to) }

    /// 先扣手續費，再以扣除匯差後的匯率兌換
    func convertNet(_ amount: Decimal, from: String, to: String, fee: FeeSettings) -> Decimal? {
        if from == to { return amount }
        var net = amount - amount * fee.percent / 100
        if fee.fixedTWD != 0 {
            guard let fixed = convert(fee.fixedTWD, from: "TWD", to: from) else { return nil }
            net -= fixed
        }
        return convert(max(net, 0), from: from, to: to).map { $0 * (100 - fee.spread) / 100 }
    }
}
