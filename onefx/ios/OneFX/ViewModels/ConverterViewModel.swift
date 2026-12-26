import Foundation
import Observation

@MainActor @Observable
final class ConverterViewModel {
    enum Status { case loading, live, offline, none }

    var prefs: Preferences { didSet { if prefs != oldValue { store.save(prefs, .preferences) } } }
    private(set) var snapshot: RateSnapshot?
    private(set) var history: RateHistory?
    private(set) var status = Status.loading
    private(set) var historyLoading = false
    var toast: String?

    private let store: LocalStore
    private let service: RateService
    private var refreshing = false
    private var lastAttempt = Date.distantPast
    var needsRefresh: Bool { Date.now.timeIntervalSince(lastAttempt) > 1800 }

    init(store: LocalStore = LocalStore(), service: RateService = RateService()) {
        self.store = store
        self.service = service
        var loaded = store.load(Preferences.self, .preferences) ?? Preferences()
        if loaded.codes.count != 6 || !loaded.codes.allSatisfy({ CurrencyCatalog.byCode[$0] != nil }) { loaded = Preferences() }
        prefs = loaded
        snapshot = store.load(RateSnapshot.self, .rates)
        history = store.load(RateHistory.self, .history)
    }

    // MARK: 換算

    var converter: Converter {
        Converter(rates: snapshot?.rates ?? [:], mode: prefs.mode, bank: prefs.bank, custom: prefs.custom)
    }
    var marketConverter: Converter { Converter(rates: snapshot?.rates ?? [:]) }

    func value(of code: String) -> Decimal? {
        guard let amount = prefs.calculator.value else { return nil }
        return prefs.fee.enabled
            ? converter.convertNet(amount, from: prefs.anchor, to: code, fee: prefs.fee)
            : converter.convert(amount, from: prefs.anchor, to: code)
    }

    func amountText(_ code: String) -> String {
        value(of: code).map { Format.amount($0, places: prefs.places) } ?? "—"
    }

    func displayText(_ code: String) -> String {
        code == prefs.anchor ? Format.expression(prefs.calculator.expression) : amountText(code)
    }

    /// 金額下方的說明文字
    func detailText(_ code: String) -> String {
        if code == prefs.active {
            if code == prefs.anchor, prefs.calculator.hasOperator, prefs.calculator.value != nil { return "= " + amountText(code) }
            return "基準貨幣"
        }
        guard let rate = converter.rate(from: code, to: prefs.active) else { return "無匯率資料" }
        return "1 \(code) = \(Format.rate(rate, significant: 5)) \(prefs.active)"
    }

    func isCustom(_ code: String) -> Bool {
        code != prefs.active && (prefs.custom[code] != nil || prefs.custom[prefs.active] != nil)
    }

    /// 最近兩個報價日的漲跌幅
    func dayChange(_ code: String) -> Double? {
        guard code != prefs.active, prefs.mode == .market, !isCustom(code), let history else { return nil }
        return RateHistory.change(Array(history.series(code, base: prefs.active, days: 14).suffix(2)))
    }

    // MARK: 輸入

    func select(_ code: String) {
        prefs.active = code
        if prefs.trendCode == code { prefs.trendCode = prefs.codes.first { $0 != code } ?? code }
    }

    /// 真正開始輸入時，才讓選取的貨幣成為輸入來源
    private func takeOver() {
        guard prefs.anchor != prefs.active else { return }
        let current = value(of: prefs.active)?.rounded(prefs.places).plainString ?? "0"
        prefs.anchor = prefs.active
        prefs.calculator = Calculator(expression: current, fresh: true)
    }

    func press(_ key: Calculator.Key) {
        takeOver()
        if !prefs.calculator.press(key) { show("無法除以零") }
    }

    func setAmount(_ amount: Int) {
        prefs.anchor = prefs.active
        prefs.calculator = Calculator(expression: String(amount), fresh: true)
    }

    // MARK: 幣別管理

    func move(from source: IndexSet, to destination: Int) {
        var codes = prefs.codes
        let moving = source.map { codes[$0] }
        let target = destination - source.filter { $0 < destination }.count
        codes.removeAll { moving.contains($0) }
        codes.insert(contentsOf: moving, at: target)
        prefs.codes = codes
    }

    /// 更換貨幣；新貨幣已在畫面上時，兩者對調位置
    func replace(_ old: String, with new: String) {
        guard old != new, let i = prefs.codes.firstIndex(of: old) else { return }
        if let j = prefs.codes.firstIndex(of: new) {
            prefs.codes.swapAt(i, j)
            return
        }
        if prefs.active == old {
            takeOver()
            prefs.active = new
            prefs.anchor = new
        } else if prefs.anchor == old {
            takeOver()
        }
        if prefs.trendCode == old { prefs.trendCode = new }
        prefs.codes[i] = new
        Task { await loadHistory() }
    }

    func toggleFavorite(_ code: String) {
        if let i = prefs.favorites.firstIndex(of: code) { prefs.favorites.remove(at: i) } else { prefs.favorites.append(code) }
    }

    // MARK: 銀行牌價與重設

    func setBank(_ code: String, _ keyPath: WritableKeyPath<BankQuote, Decimal?>, _ value: Decimal?) {
        var quote = prefs.bank[code] ?? BankQuote()
        guard quote[keyPath: keyPath] != value else { return }
        quote[keyPath: keyPath] = value
        prefs.bank[code] = quote.isEmpty ? nil : quote
        prefs.bankUpdated = .now
        if prefs.bank.isEmpty { prefs.mode = .market }
    }

    func reset() {
        var fresh = Preferences()
        fresh.alerts = prefs.alerts
        prefs = fresh
    }

    // MARK: 更新

    var statusTitle: String {
        if prefs.mode != .market { return prefs.mode.longTitle }
        return switch status {
        case .loading: "更新中"
        case .live: "市場參考"
        case .offline: "離線"
        case .none: "無法連線"
        }
    }

    var statusDetail: String {
        if prefs.mode != .market {
            return "自行輸入" + (prefs.bankUpdated.map { " · \($0.formatted(.dateTime.month(.defaultDigits).day())) 牌價" } ?? "")
        }
        guard let snapshot else { return status == .loading ? "正在取得匯率" : "尚未取得匯率，請連線後重新整理" }
        return status == .offline ? "沿用 \(snapshot.updatedText) 的匯率 · \(snapshot.source)" : "\(snapshot.source) · \(snapshot.updatedText) 更新"
    }

    func refresh(manual: Bool = false) async {
        guard !refreshing else { return }
        refreshing = true
        lastAttempt = .now
        status = .loading
        // 使用獨立工作，下拉或畫面切換取消時不會中斷更新
        let service = service
        let result = await Task { try? await service.latest() }.value
        if let result {
            snapshot = result
            store.save(result, .rates)
            status = .live
        } else {
            status = snapshot == nil ? .none : .offline
        }
        refreshing = false
        if manual { show(result == nil ? "更新失敗，請檢查網路" : "匯率已更新") }
        if result != nil { await checkAlerts() }
        await loadHistory()
    }

    func loadHistory() async {
        let need = Set(prefs.codes + ["TWD", "USD"])
        if let history, history.day == DayFormat.string(.now), need.isSubset(of: history.codes) { return }
        guard !historyLoading else { return }
        historyLoading = true
        if let result = try? await service.history(codes: need) {
            history = result
            store.save(result, .history)
        }
        historyLoading = false
    }

    // MARK: 通知

    func addAlert(_ alert: RateAlert) async {
        prefs.alerts.append(alert)
        if await !AlertService.requestPermission() { show("請到系統設定開啟通知，才能收到到價提醒") }
        if status == .live { await checkAlerts() }
        AlertService.schedule(ifNeeded: prefs.alerts)
    }

    private func checkAlerts() async {
        guard let snapshot else { return }
        let result = AlertService.evaluate(prefs.alerts, rates: snapshot.rates)
        guard !result.hits.isEmpty else { return }
        prefs.alerts = result.alerts
        show("到價：" + result.hits.map { "1 \($0.0.from) = \(Format.rate($0.1)) \($0.0.to)" }.joined(separator: "、"))
        await AlertService.notify(result.hits)
    }

    /// 背景更新可能已改寫檔案，回到前景時同步通知狀態
    func syncFromBackground() {
        guard let saved = store.load(Preferences.self, .preferences) else { return }
        for alert in saved.alerts where alert.triggeredAt != nil {
            if let i = prefs.alerts.firstIndex(where: { $0.id == alert.id }) { prefs.alerts[i].triggeredAt = alert.triggeredAt }
        }
    }

    // MARK: 分享

    var shareText: String {
        var lines = ["一匯五 OneFX 匯率換算"]
        lines += prefs.codes.map { "\(CurrencyCatalog.currency($0).flag) \($0) \(CurrencyCatalog.currency($0).zh)　\(amountText($0))" }
        var note = prefs.codes.contains { prefs.custom[$0] != nil } ? "匯率：含自訂匯率" : "匯率：\(prefs.mode.longTitle)" + (prefs.mode == .market ? "" : "（自行輸入牌價）")
        if prefs.fee.enabled { note += "，已扣手續費與匯差" }
        if prefs.mode == .market, let snapshot {
            note += "｜\(snapshot.source)｜\(snapshot.updated.formatted(.dateTime.year().month(.defaultDigits).day()))" + (status == .live ? "" : "（非最新）")
        }
        return (lines + [note]).joined(separator: "\n")
    }

    var lineURL: URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return shareText.addingPercentEncoding(withAllowedCharacters: allowed).flatMap { URL(string: "https://line.me/R/share?text=\($0)") }
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            if toast == message { toast = nil }
        }
    }
}
