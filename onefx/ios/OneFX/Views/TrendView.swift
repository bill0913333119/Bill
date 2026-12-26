import Charts
import SwiftUI

struct TrendView: View {
    @Environment(ConverterViewModel.self) private var model
    @State private var selected: Date?

    private var code: String {
        let prefs = model.prefs
        return prefs.codes.contains(prefs.trendCode) && prefs.trendCode != prefs.active
            ? prefs.trendCode : prefs.codes.first { $0 != prefs.active } ?? prefs.active
    }

    var body: some View {
        @Bindable var model = model
        let base = model.prefs.active
        let points = model.history?.series(code, base: base, days: model.prefs.trendDays) ?? []
        let current = selected.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        } ?? points.last

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(current.map { "1 \(code) = \(text($0.value)) \(base)" } ?? "\(code) / \(base)")
                    .font(.system(size: 24, weight: .bold)).monospacedDigit()
                if let change = RateHistory.change(points) { ChangeLabel(percent: change).fontWeight(.semibold) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)

            if points.count > 1 { chart(points, current) } else { placeholder }

            if let current, let low = points.map(\.value).min(), let high = points.map(\.value).max() {
                Text("\(current.date.formatted(.dateTime.year().month(.defaultDigits).day()))　最高 \(text(high))　最低 \(text(low))　來源 [Frankfurter](https://frankfurter.dev) 每日參考匯率")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            Picker("期間", selection: $model.prefs.trendDays) {
                Text("7 天").tag(7)
                Text("30 天").tag(30)
                Text("90 天").tag(90)
                Text("1 年").tag(365)
            }
            Picker("貨幣", selection: Binding(get: { code }, set: { model.prefs.trendCode = $0 })) {
                ForEach(model.prefs.codes.filter { $0 != base }, id: \.self) { Text($0).tag($0) }
            }
        }
        .pickerStyle(.segmented)
        .foregroundStyle(Theme.ink)
        .task { await model.loadHistory() }
    }

    private func text(_ value: Double) -> String {
        Decimal(shortest: value).map { Format.rate($0) } ?? "—"
    }

    private var placeholder: some View {
        Text(model.historyLoading ? "走勢載入中…" : model.history == nil ? "走勢資料需要連線取得" : "這個幣別組合沒有歷史資料")
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func chart(_ points: [RateHistory.Point], _ current: RateHistory.Point?) -> some View {
        let values = points.map(\.value)
        let low = values.min() ?? 0, high = values.max() ?? 1
        let margin = max((high - low) * 0.08, high * 0.0002)
        return Chart {
            ForEach(points) { point in
                AreaMark(x: .value("日期", point.date), yStart: .value("下緣", low - margin), yEnd: .value("匯率", point.value))
                    .foregroundStyle(Theme.emerald.opacity(0.14))
                LineMark(x: .value("日期", point.date), y: .value("匯率", point.value))
                    .foregroundStyle(Theme.emerald)
                    .lineStyle(.init(lineWidth: 2.5, lineJoin: .round))
            }
            if let current {
                if selected != nil { RuleMark(x: .value("日期", current.date)).foregroundStyle(Theme.muted) }
                PointMark(x: .value("日期", current.date), y: .value("匯率", current.value)).foregroundStyle(Theme.emerald).symbolSize(80)
            }
        }
        .chartYScale(domain: (low - margin)...(high + margin))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.month(.defaultDigits).day()) } }
        .chartXSelection(value: $selected)
        .frame(minHeight: 110)
        .accessibilityLabel("\(code) 匯率走勢")
    }
}

struct TrendSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TrendView()
                .padding()
                .background(Theme.background)
                .navigationTitle("匯率走勢")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.fraction(0.72), .large])
    }
}
