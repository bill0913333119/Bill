import Foundation

struct Currency: Codable, Identifiable, Hashable {
    let code: String
    let flag: String
    /// 中文幣名
    let zh: String
    /// 使用國家／地區（空白分隔，供搜尋）
    let places: String
    let en: String
    let countries: String

    var id: String { code }
    var place: String { places.components(separatedBy: " ").first ?? places }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "臺", with: "台")
    }

    func matches(_ query: String) -> Bool {
        let q = Self.normalize(query.trimmingCharacters(in: .whitespaces))
        return q.isEmpty || Self.normalize([code, zh, places, en, countries].joined(separator: " ")).contains(q)
    }
}

enum CurrencyCatalog {
    static let all: [Currency] = {
        guard let url = Bundle.main.url(forResource: "currencies", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Currency].self, from: data) else {
            assertionFailure("currencies.json 遺失")
            return []
        }
        return list
    }()

    static let byCode = Dictionary(uniqueKeysWithValues: all.map { ($0.code, $0) })

    static func currency(_ code: String) -> Currency {
        byCode[code] ?? Currency(code: code, flag: "", zh: code, places: "", en: code, countries: "")
    }
}
