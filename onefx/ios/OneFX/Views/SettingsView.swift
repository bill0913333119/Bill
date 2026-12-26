import SwiftUI

/// 只接受合法非負小數的輸入欄；空白代表 nil
struct DecimalField: View {
    let title: String
    var prompt = ""
    var maximum: Decimal?
    let value: Decimal?
    let onChange: (Decimal?) -> Void
    @State private var text = ""
    @State private var invalid = false

    var body: some View {
        TextField(prompt.isEmpty ? title : prompt, text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .foregroundStyle(invalid ? Color.red : .primary)
            .accessibilityLabel(title)
            .onAppear { text = value?.plainString ?? "" }
            .onChange(of: text) { _, new in
                if new.isEmpty { invalid = false; onChange(nil); return }
                let parsed = Decimal(input: new)
                invalid = parsed == nil || maximum.map { parsed! > $0 } ?? false
                if !invalid { onChange(parsed) }
            }
    }
}

struct SettingsView: View {
    @Environment(ConverterViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingReset = false

    private var others: [String] { model.prefs.codes.filter { $0 != "TWD" } }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("顯示") {
                    Picker("小數點位數", selection: $model.prefs.places) { ForEach(0..<7, id: \.self) { Text("\($0)").tag($0) } }
                    Picker("外觀", selection: $model.prefs.appearance) { ForEach(Appearance.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    Toggle("套用到主畫面換算", isOn: $model.prefs.fee.enabled)
                    LabeledContent("手續費 %") { DecimalField(title: "手續費百分比", prompt: "0", maximum: 100, value: model.prefs.fee.percent) { model.prefs.fee.percent = $0 ?? 0 } }
                    LabeledContent("固定手續費（台幣）") { DecimalField(title: "固定手續費", prompt: "0", value: model.prefs.fee.fixedTWD) { model.prefs.fee.fixedTWD = $0 ?? 0 } }
                    LabeledContent("匯差 %") { DecimalField(title: "匯差百分比", prompt: "0", maximum: 100, value: model.prefs.fee.spread) { model.prefs.fee.spread = $0 ?? 0 } }
                } header: { Text("手續費與匯差") } footer: { Text(feeSummary) }
                Section {
                    ForEach(others, id: \.self) { code in
                        LabeledContent("\(CurrencyCatalog.currency(code).flag) 1 \(code) = ? TWD") {
                            DecimalField(title: "\(code) 自訂匯率", prompt: model.marketConverter.rate(from: code, to: "TWD").map { Format.rate($0) } ?? "", value: model.prefs.custom[code]) {
                                model.prefs.custom[code] = $0 == 0 ? nil : $0
                            }
                        }
                    }
                } header: { Text("自訂匯率") } footer: { Text("填入後優先使用你的匯率，清空即恢復市場參考匯率。") }
                Section {
                    ForEach(others, id: \.self) { code in
                        HStack {
                            Text("\(CurrencyCatalog.currency(code).flag) \(code)")
                            DecimalField(title: "\(code) 買入", prompt: "買入", value: model.prefs.bank[code]?.buy) { model.setBank(code, \.buy, $0 == 0 ? nil : $0) }
                            DecimalField(title: "\(code) 賣出", prompt: "賣出", value: model.prefs.bank[code]?.sell) { model.setBank(code, \.sell, $0 == 0 ? nil : $0) }
                        }
                    }
                } header: { Text("銀行牌價（1 外幣 = ? 台幣）") } footer: {
                    Text("填入往來銀行公布的牌價後，主畫面會出現「市場／買入／賣出」切換。買入是銀行向你買外幣，賣出是銀行賣外幣給你。可參考[臺灣銀行牌告](https://rate.bot.com.tw/xrt?Lang=zh-TW)。")
                }
                Section {
                    if let snapshot = model.snapshot {
                        LabeledContent("來源") { Link(snapshot.source, destination: snapshot.sourceURL) }
                        LabeledContent("資料時間", value: snapshot.updated.formatted(date: .numeric, time: snapshot.dateOnly ? .omitted : .shortened))
                    } else { Text("尚未取得匯率") }
                    LabeledContent("走勢來源") { Link("Frankfurter", destination: URL(string: "https://frankfurter.dev")!) }
                } header: { Text("匯率資料") } footer: {
                    Text("市場參考匯率每日更新，不是逐秒報價，實際成交以銀行為準。所有設定只存在這台裝置，不需要註冊帳號。")
                }
                Section { Button("恢復預設六種貨幣與設定", role: .destructive) { confirmingReset = true } }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("恢復預設？自訂匯率、牌價與收藏會清除。", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("恢復預設", role: .destructive) { model.reset(); dismiss() }
            }
        }
    }

    private var feeSummary: String {
        let from = model.prefs.active
        guard let to = model.prefs.codes.first(where: { $0 != from }), let amount = model.prefs.calculator.value,
              let input = model.converter.convert(amount, from: model.prefs.anchor, to: from),
              let gross = model.converter.convert(input, from: from, to: to),
              let net = model.converter.convertNet(input, from: from, to: to, fee: model.prefs.fee) else { return "" }
        return "試算：\(Format.amount(input, places: 2)) \(from) 實際可換 \(Format.amount(net, places: 2)) \(to)，因費用少 \(Format.amount(gross - net, places: 2)) \(to)。"
    }
}
