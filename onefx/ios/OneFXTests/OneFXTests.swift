import SwiftUI
import XCTest
@testable import OneFX

final class ConversionTests: XCTestCase {
    struct Vectors: Decodable {
        struct Bank: Decodable { let buy: String; let sell: String }
        struct Fee: Decodable { let percent: String; let fixedTWD: String; let spread: String }
        struct Conversion: Decodable {
            let amount: String, from: String, to: String, mode: RateMode
            let custom: [String: String], fee: Fee?, places: Int, expect: String
        }
        struct Expression: Decodable { let expr: String; let expect: String? }
        struct Keys: Decodable { let keys: [String]; let expr: String }
        let rates: [String: String], bank: [String: Bank]
        let conversions: [Conversion], expressions: [Expression], keypresses: [Keys]
    }

    /// 與網頁版共用、由 Python decimal 獨立產生的驗證向量
    static let vectors: Vectors = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../shared/test-vectors.json")
        return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }()

    private func d(_ text: String) -> Decimal { Decimal(input: text)! }

    func testConversionsMatchIndependentCalculation() {
        let v = Self.vectors
        XCTAssertEqual(v.conversions.count, 400)
        for c in v.conversions {
            let converter = Converter(rates: v.rates.mapValues(d), mode: c.mode,
                                      bank: v.bank.mapValues { BankQuote(buy: d($0.buy), sell: d($0.sell)) }, custom: c.custom.mapValues(d))
            let result = c.fee.map {
                converter.convertNet(d(c.amount), from: c.from, to: c.to, fee: FeeSettings(enabled: true, percent: d($0.percent), fixedTWD: d($0.fixedTWD), spread: d($0.spread)))
            } ?? converter.convert(d(c.amount), from: c.from, to: c.to)
            XCTAssertEqual(result?.fixed(c.places), c.expect, "\(c.amount) \(c.from)→\(c.to) \(c.mode)")
        }
    }

    func testExpressions() {
        for e in Self.vectors.expressions { XCTAssertEqual(Calculator.evaluate(e.expr)?.rounded(8).plainString, e.expect, e.expr) }
    }

    func testKeypad() {
        for k in Self.vectors.keypresses {
            var calculator = Calculator()
            k.keys.forEach { calculator.press(.init($0)) }
            XCTAssertEqual(calculator.expression, k.expr, k.keys.joined(separator: " "))
        }
        var calculator = Calculator()
        XCTAssertFalse(["9", "/", "0", "="].map { calculator.press(.init($0)) }.last!)
    }

    func testFormatting() {
        XCTAssertEqual(Format.amount(1_000_000, places: 2), "1,000,000.00")
        XCTAssertEqual(Format.amount(-d("1234.565"), places: 2), "-1,234.57")
        XCTAssertEqual(Format.amount(d("0.005"), places: 2), "0.01")
        XCTAssertEqual(Format.expression("1000+500*"), "1,000 + 500 ×")
        XCTAssertEqual(Format.rate(d("0.000123456789")), "0.000123457")
        XCTAssertEqual(Format.rate(d("26315.4471")), "26,315.4")
        XCTAssertEqual(Format.rate(1_000_000), "1,000,000")
    }

    func testDecimalInputRejectsGarbage() {
        for bad in ["", "abc", "1.2.3", "12a", "-1", "1,000", "."] { XCTAssertNil(Decimal(input: bad), bad) }
        XCTAssertEqual(Decimal(input: ".5"), d("0.5"))
        XCTAssertEqual(Decimal(shortest: 33.0314)?.plainString, "33.0314")
        XCTAssertEqual(Decimal(shortest: 1.5e-7)?.plainString, "0.00000015")
    }

    func testMissingRatesNeverProduceNumbers() {
        XCTAssertNil(Converter(rates: [:]).convert(1, from: "USD", to: "TWD"))
        XCTAssertNil(Converter(rates: ["USD": 1, "TWD": 33], mode: .buy).convert(1, from: "USD", to: "TWD"))
    }
}

final class ServiceTests: XCTestCase {
    func testParserRejectsBadResponses() {
        for bad in ["{}", "[]", #"{"result":"error"}"#, #"{"result":"success","base_code":"USD","time_last_update_unix":1,"rates":{"TWD":0}}"#] {
            XCTAssertThrowsError(try RateParser.exchangeRateAPI(Data(bad.utf8)))
        }
        XCTAssertThrowsError(try RateParser.currencyAPI(Data(#"{"date":"2026-01-01","usd":{"twd":31}}"#.utf8)))
    }

    func testCatalogue() {
        XCTAssertGreaterThanOrEqual(CurrencyCatalog.all.count, 100)
        func first(_ q: String) -> String? { CurrencyCatalog.all.first { $0.matches(q) }?.code }
        XCTAssertEqual(first("韓國"), "KRW")
        XCTAssertEqual(first("英鎊"), "GBP")
        XCTAssertEqual(first("baht"), "THB")
        XCTAssertEqual(first("vnd"), "VND")
        XCTAssertEqual(first("臺灣"), "TWD")
    }

    func testHistoryChange() throws {
        let rows = try RateParser.history(Data(#"[{"date":"2026-01-01","base":"USD","quote":"TWD","rate":30},{"date":"2026-01-02","base":"USD","quote":"TWD","rate":33}]"#.utf8))
        let points = RateHistory(day: "", codes: [], rows: rows).series("USD", base: "TWD", days: 7, now: DayFormat.date("2026-01-03")!)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(RateHistory.change(points)!, 10, accuracy: 1e-9)
    }

    func testStatusTimeIs24Hour() {
        let date = Date(timeIntervalSince1970: 1_798_243_351) // 2026-12-26 00:02:31 UTC
        XCTAssertEqual(DayFormat.status(date, timed: true, timeZone: .gmt), "12/26 00:02")
        XCTAssertEqual(DayFormat.status(date, timed: false, timeZone: .gmt), "12/26")
    }

    func testAlerts() {
        let rates: [String: Decimal] = ["USD": 1, "TWD": 33]
        let alerts = [RateAlert(from: "USD", to: "TWD", direction: .atLeast, target: 33), RateAlert(from: "USD", to: "TWD", direction: .atMost, target: 32)]
        let first = AlertService.evaluate(alerts, rates: rates)
        XCTAssertEqual(first.hits.count, 1)
        XCTAssertEqual(AlertService.evaluate(first.alerts, rates: rates).hits.count, 0, "同一通知不可重複發送")
    }

    /// 連線到真實 API：驗證目錄內所有貨幣都有報價
    func testLiveRates() async throws {
        let snapshot = try await RateService().latest()
        XCTAssertLessThan(Date.now.timeIntervalSince(snapshot.updated), 4 * 86_400)
        XCTAssertEqual(CurrencyCatalog.all.map(\.code).filter { snapshot.rates[$0] == nil }, [])
        let history = try await RateService().history(codes: ["TWD", "JPY", "EUR"])
        XCTAssertGreaterThan(history.series("USD", base: "TWD", days: 365).count, 200)
    }
}

@MainActor final class ViewModelTests: XCTestCase {
    private var store = LocalStore()

    override func setUp() async throws {
        store.directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        // 測試專用固定數值
        store.save(RateSnapshot(rates: ["USD": 1, "TWD": Decimal(string: "33.0314")!, "JPY": 160, "CNY": 7, "SGD": Decimal(string: "1.3")!, "EUR": Decimal(string: "0.9")!, "KRW": 1400],
                                updated: .now, source: "測試", sourceURL: URL(string: "https://example.com")!), .rates)
    }

    private func type(_ model: ConverterViewModel, _ keys: String) { keys.split(separator: " ").forEach { model.press(.init(String($0))) } }

    func testEveryCurrencyCanBeTheBase() {
        let model = ConverterViewModel(store: store)
        for code in model.prefs.codes {
            model.select(code)
            type(model, "AC 1 00")
            XCTAssertEqual(model.prefs.anchor, code)
            for other in model.prefs.codes where other != code {
                XCTAssertEqual(model.value(of: other), model.converter.convert(100, from: code, to: other))
            }
        }
    }

    func testSelectingDoesNotDriftAndTypingTakesOver() {
        let model = ConverterViewModel(store: store)
        model.select("USD")
        XCTAssertEqual(model.displayText("TWD"), "10,000")
        type(model, "1 000")
        XCTAssertEqual(model.amountText("TWD"), "33,031.40")
    }

    func testReorderReplaceAndPersistence() {
        let model = ConverterViewModel(store: store)
        model.move(from: IndexSet(integer: 5), to: 0)
        model.replace("TWD", with: "KRW")
        XCTAssertEqual(model.prefs.codes, ["EUR", "KRW", "USD", "JPY", "CNY", "SGD"])
        XCTAssertEqual(model.prefs.active, "KRW")
        model.replace("EUR", with: "SGD")
        let reloaded = ConverterViewModel(store: store)
        XCTAssertEqual(reloaded.prefs, model.prefs)
        XCTAssertEqual(reloaded.prefs.codes, ["SGD", "KRW", "USD", "JPY", "CNY", "EUR"])
        XCTAssertEqual(reloaded.snapshot?.rates["TWD"]?.plainString, "33.0314", "快取必須保留精確匯率")
    }

    func testBankModeUsesOnlyEnteredQuotes() {
        let model = ConverterViewModel(store: store)
        model.setBank("USD", \.buy, 32)
        model.prefs.mode = .buy
        model.select("USD")
        type(model, "AC 1 00")
        XCTAssertEqual(model.amountText("TWD"), "3,200.00")
        XCTAssertEqual(model.amountText("JPY"), "—")
        model.setBank("USD", \.buy, nil)
        XCTAssertEqual(model.prefs.mode, .market)
    }

    func testShareLinkForLine() {
        let model = ConverterViewModel(store: store)
        XCTAssertEqual(model.shareText.components(separatedBy: "\n").count, 8)
        XCTAssertTrue(model.lineURL?.absoluteString.hasPrefix("https://line.me/R/share?text=") ?? false)
    }
}

/// 以各種裝置尺寸實際繪製畫面；CI 會把圖片存成附件供人檢查
@MainActor final class LayoutTests: XCTestCase {
    private static func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        (view as? T) ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }

    func testScreensRender() async throws {
        var store = LocalStore()
        store.directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = ConverterViewModel(store: store)
        await model.refresh()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        // 尺寸為扣除該裝置安全區域後的可用範圍
        let screens: [(String, CGSize, AnyView)] = [
            ("ipad-landscape", CGSize(width: 1194, height: 790), AnyView(HomeView())),
            ("iphone-landscape", CGSize(width: 734, height: 372), AnyView(HomeView())),
            ("iphone-se", CGSize(width: 375, height: 647), AnyView(HomeView())),
            ("settings", CGSize(width: 393, height: 1500), AnyView(SettingsView())),
            ("alerts", CGSize(width: 393, height: 800), AnyView(AlertsView())),
            ("picker", CGSize(width: 393, height: 800), AnyView(CurrencyPicker(replacing: "EUR"))),
            ("trend", CGSize(width: 393, height: 600), AnyView(TrendSheet())),
        ]
        for (name, size, view) in screens {
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
            let controller = UIHostingController(rootView: view.environment(model))
            controller.safeAreaRegions = []
            window.rootViewController = controller
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .seconds(1))
            if name.hasPrefix("ip") {
                let list = try XCTUnwrap(Self.find(UICollectionView.self, in: window), name)
                XCTAssertEqual(list.numberOfItems(inSection: 0), 6)
                XCTAssertLessThanOrEqual(list.contentSize.height, list.bounds.height + 1, "\(name)：六種貨幣必須同時完整顯示")
            }
            let image = UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            let png = try XCTUnwrap(image.pngData())
            XCTAssertGreaterThan(png.count, 10_000, name)
            try? png.write(to: URL(fileURLWithPath: "/tmp/shots/\(name).png"))
            window.isHidden = true
        }
    }
}
