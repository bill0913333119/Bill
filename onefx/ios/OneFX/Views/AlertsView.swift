import SwiftUI

struct AlertsView: View {
    @Environment(ConverterViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var from = ""
    @State private var to = ""
    @State private var direction = RateAlert.Direction.atLeast
    @State private var target: Decimal?
    @State private var fieldID = UUID()

    private var valid: Bool { from != to && (target ?? 0) > 0 }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    Picker("幣別", selection: $from) { options }
                    Picker("計價貨幣", selection: $to) { options }
                    Picker("條件", selection: $direction) {
                        Text("漲到（含）以上").tag(RateAlert.Direction.atLeast)
                        Text("跌到（含）以下").tag(RateAlert.Direction.atMost)
                    }
                    LabeledContent("目標匯率") { DecimalField(title: "目標匯率", value: nil) { target = $0 }.id(fieldID) }
                    Button("新增通知") {
                        guard let target else { return }
                        let alert = RateAlert(from: from, to: to, direction: direction, target: target)
                        self.target = nil
                        fieldID = UUID()
                        Task { await model.addAlert(alert) }
                    }
                    .disabled(!valid)
                } footer: {
                    if from != to, let rate = model.marketConverter.rate(from: from, to: to) {
                        Text("目前 1 \(from) = \(Format.rate(rate)) \(to)")
                    } else { Text("請選擇兩種不同的貨幣") }
                }
                Section {
                    if model.prefs.alerts.isEmpty { Text("還沒有設定任何通知").foregroundStyle(.secondary) }
                    ForEach(model.prefs.alerts) { alert in
                        VStack(alignment: .leading) {
                            Text("1 \(alert.from) \(alert.direction == .atLeast ? "≥" : "≤") \(Format.rate(alert.target, significant: 10)) \(alert.to)")
                            Text(alert.triggeredAt.map { "已到價 \($0.formatted(date: .numeric, time: .shortened))" } ?? "監看中")
                                .font(.footnote).foregroundStyle(alert.triggeredAt == nil ? Color.secondary : Theme.emeraldText)
                        }
                    }
                    .onDelete { model.prefs.alerts.remove(atOffsets: $0) }
                } header: {
                    HStack { Text("已設定"); Spacer(); if !model.prefs.alerts.isEmpty { EditButton().font(.footnote) } }
                } footer: {
                    Text("依市場參考匯率判斷。App 會在背景定時檢查，實際時間由 iOS 安排，不保證即時。")
                }
            }
            .navigationTitle("到價通知")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .onAppear {
                to = model.prefs.active
                from = model.prefs.codes.first { $0 != to } ?? to
            }
        }
    }

    private var options: some View {
        ForEach(model.prefs.codes, id: \.self) { Text("\($0) \(CurrencyCatalog.currency($0).zh)").tag($0) }
    }
}
