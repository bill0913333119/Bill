import Foundation

struct Calculator: Codable, Equatable {
    enum Key: Hashable {
        case digits(String), point, op(Character), equals, delete, clear

        init(_ text: String) {
            switch text {
            case "AC": self = .clear
            case "DEL": self = .delete
            case "=": self = .equals
            case ".": self = .point
            case "+", "-", "*", "/": self = .op(Character(text))
            default: self = .digits(text)
            }
        }
    }

    static let maxIntegerDigits = 15
    static let maxFractionDigits = 8
    private static let operators: Set<Character> = ["+", "-", "*", "/"]

    var expression = "0"
    /// 剛按下等號或快捷金額：下一個數字會重新開始輸入
    var fresh = false

    var value: Decimal? { Self.evaluate(expression) }
    var hasOperator: Bool { expression.dropFirst().contains { Self.operators.contains($0) } }

    private mutating func set(_ text: String) {
        expression = text.isEmpty || text == "-" ? "0" : text
        fresh = false
    }

    /// 回傳 false 代表無法計算（除以零或數值過大）
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        switch key {
        case .clear: set("0")
        case .delete: set(String(expression.dropLast()))
        case .equals:
            guard let result = value else { fresh = false; return false }
            set(result.rounded(Self.maxFractionDigits).plainString)
            fresh = true
        case .op(let op):
            var text = expression
            if text.hasSuffix(".") { text.removeLast() }
            if let last = text.last, Self.operators.contains(last) { text.removeLast() }
            if text.count <= 60 { set(text + String(op)) }
        case .point:
            if fresh { expression = "" }
            let current = currentNumber
            if current.contains(".") { set(expression) } else { set(expression + (current.isEmpty ? "0." : ".")) }
        case .digits(let digits):
            if fresh { expression = "" }
            var next = currentNumber
            let head = String(expression.dropLast(next.count))
            for d in digits {
                if next == "0" { next = "" }
                let parts = next.split(separator: ".", omittingEmptySubsequences: false)
                if parts.count > 1 ? parts[1].count >= Self.maxFractionDigits : next.count >= Self.maxIntegerDigits { break }
                next.append(d)
            }
            set(head + next)
        }
        return true
    }

    private var currentNumber: String {
        String(expression.reversed().prefix { $0.isNumber || $0 == "." }.reversed())
    }

    static func evaluate(_ source: String) -> Decimal? {
        var text = source
        while text.count > 1, let last = text.last, operators.contains(last) { text.removeLast() }
        var numbers: [Decimal] = [], ops: [Character] = [], token = ""
        for (i, c) in text.enumerated() {
            if operators.contains(c), i > 0 {
                guard let n = parse(token) else { return nil }
                numbers.append(n); ops.append(c); token = ""
            } else { token.append(c) }
        }
        guard let last = parse(token) else { return nil }
        numbers.append(last)

        var sum = [numbers[0]]
        for (op, n) in zip(ops, numbers.dropFirst()) {
            switch op {
            case "+": sum.append(n)
            case "-": sum.append(-n)
            case "*": sum[sum.count - 1] *= n
            default:
                if n == 0 { return nil }
                sum[sum.count - 1] /= n
            }
        }
        let total = sum.reduce(Decimal(0), +)
        return total.isNaN ? nil : total
    }

    private static func parse(_ token: String) -> Decimal? {
        token.hasPrefix("-") ? Decimal(input: String(token.dropFirst())).map { -$0 } : Decimal(input: token)
    }
}
