import Foundation

/// 金額與匯率一律使用 Decimal，不以 Double 計算。
extension Decimal {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// 嚴格解析：只接受 ASCII 數字與一個小數點（Decimal(string:) 會默默截斷不合法字尾）。
    init?(input: String) {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard text.range(of: #"^(\d+\.?\d*|\.\d+)$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text.hasPrefix(".") ? "0" + text : text, locale: Self.posix) else { return nil }
        self = value
    }

    /// API 的 JSON 數字以最短十進位字串轉換，避免帶入二進位浮點誤差。
    init?(shortest value: Double) {
        guard value.isFinite, let decimal = Decimal(string: "\(value)", locale: Self.posix) else { return nil }
        self = decimal
    }

    /// 四捨五入（遠離零）
    func rounded(_ places: Int) -> Decimal {
        var source = self, result = Decimal()
        NSDecimalRound(&result, &source, places, .plain)
        return result
    }

    var plainString: String { NSDecimalNumber(decimal: self).description(withLocale: Self.posix) }

    /// 不含千分位、固定小數位數
    func fixed(_ places: Int) -> String {
        let value = rounded(places)
        let negative = value < 0
        let parts = (negative ? -value : value).plainString.components(separatedBy: ".")
        let fraction = parts.count > 1 ? parts[1] : ""
        let body = places == 0 ? parts[0] : parts[0] + "." + fraction.padding(toLength: places, withPad: "0", startingAt: 0)
        return (negative ? "-" : "") + body
    }
}

enum Format {
    static func group(_ number: String) -> String {
        let negative = number.hasPrefix("-")
        let parts = (negative ? String(number.dropFirst()) : number).split(separator: ".", omittingEmptySubsequences: false)
        var out = ""
        let digits = Array(parts[0])
        for (i, c) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(c)
        }
        return (negative ? "-" : "") + out + (parts.count > 1 ? "." + parts[1] : "")
    }

    static func amount(_ value: Decimal, places: Int) -> String { group(value.fixed(places)) }

    /// 匯率以有效位數顯示，並去除尾端的零
    static func rate(_ value: Decimal, significant: Int = 6) -> String {
        guard value != 0 else { return "0" }
        let parts = abs(value).plainString.components(separatedBy: ".")
        let fraction = parts.count > 1 ? parts[1] : ""
        let places = parts[0] != "0"
            ? max(0, significant - parts[0].count)
            : min(16, fraction.prefix { $0 == "0" }.count + significant)
        return group(value.rounded(places).plainString)
    }

    static func expression(_ text: String) -> String {
        let symbols: [Character: String] = ["+": "+", "-": "−", "*": "×", "/": "÷"]
        var out = "", number = ""
        func flush() { if !number.isEmpty { out += group(number); number = "" } }
        for (i, c) in text.enumerated() {
            if let s = symbols[c] { flush(); out += i == 0 ? "−" : " \(s) " } else { number.append(c) }
        }
        flush()
        while out.hasSuffix(" ") { out.removeLast() }
        return out
    }
}
