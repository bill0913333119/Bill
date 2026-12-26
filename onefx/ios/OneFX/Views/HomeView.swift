import SwiftUI

struct HomeView: View {
    enum Sheet: Identifiable {
        case picker(String), trend, alerts, settings
        var id: String {
            switch self {
            case .picker(let code): "picker-\(code)"
            case .trend: "trend"
            case .alerts: "alerts"
            case .settings: "settings"
            }
        }
    }

    @Environment(ConverterViewModel.self) private var model
    @State private var sheet: Sheet?
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width >= 560
            let showsTrend = wide && geo.size.width >= 760 && geo.size.height >= 600
            let short = geo.size.height < 420 // iPhone 橫向
            VStack(spacing: 0) {
                header(showsTrendButton: !showsTrend, iconHeight: short ? 38 : 44)
                StatusBar(compact: short)
                if wide {
                    HStack(spacing: 16) {
                        CardList(sheet: $sheet).padding(.leading, 16).padding(.bottom, short ? 0 : 8)
                        VStack(spacing: 8) {
                            if showsTrend { TrendView().padding(.trailing, 16) } else { Spacer(minLength: 0) }
                            QuickBar().padding(.trailing, 16)
                            Keypad(keyHeight: min(84, max(40, geo.size.height * 0.086)))
                                .padding([.horizontal, .top], 12)
                                .padding(.bottom, 8)
                                .background(Theme.pad.clipShape(.rect(topLeadingRadius: 20)).ignoresSafeArea(edges: [.bottom, .trailing]))
                        }
                    }
                } else {
                    CardList(sheet: $sheet).padding(.horizontal, 16)
                    QuickBar().padding(.horizontal, 16).padding(.vertical, geo.size.height < 660 ? 5 : 8)
                    Keypad(keyHeight: min(92, max(40, geo.size.height * (geo.size.height < 660 ? 0.063 : 0.074))))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Theme.pad.ignoresSafeArea(edges: [.bottom, .horizontal]))
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .top) { toast }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .sheet(item: $sheet, onDismiss: { focused = true }) { item in
            switch item {
            case .picker(let code): CurrencyPicker(replacing: code)
            case .trend: TrendSheet()
            case .alerts: AlertsView()
            case .settings: SettingsView()
            }
        }
    }

    private func header(showsTrendButton: Bool, iconHeight: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("一匯五").font(.system(size: 21, weight: .bold))
            Text("OneFX").font(.system(size: 14, weight: .medium)).opacity(0.75).padding(.leading, 6)
            Spacer()
            if showsTrendButton { icon("chart.line.uptrend.xyaxis", "匯率走勢", iconHeight) { sheet = .trend } }
            icon("bell", "到價通知", iconHeight) { sheet = .alerts }
            icon("arrow.clockwise", "重新整理匯率", iconHeight) { Task { await model.refresh(manual: true) } }
                .symbolEffect(.pulse, isActive: model.status == .loading)
            icon("slider.horizontal.3", "設定", iconHeight) { sheet = .settings }
        }
        .foregroundStyle(.white)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 2)
        .background(Theme.navy.ignoresSafeArea(edges: [.top, .horizontal]))
    }

    private func icon(_ name: String, _ label: String, _ height: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 19, weight: .medium)).frame(width: 44, height: height).contentShape(.rect)
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder private var toast: some View {
        if let message = model.toast {
            Text(message)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 18).padding(.vertical, 11)
                .background(Theme.navy, in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.25)))
                .padding(.top, 54).padding(.horizontal, 20)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    /// iPad 外接鍵盤
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .return: model.press(.equals)
        case .escape: model.press(.clear)
        case .delete: model.press(.delete)
        default:
            guard press.characters.count == 1, "0123456789.+-*/=".contains(press.characters) else { return .ignored }
            model.press(.init(press.characters))
        }
        return .handled
    }
}

struct StatusBar: View {
    var compact = false
    @Environment(ConverterViewModel.self) private var model

    private var healthy: Bool {
        model.prefs.mode == .market && (model.status == .live || model.status == .loading)
    }

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Circle().fill(healthy ? Theme.emerald : .orange).frame(width: 8, height: 8)
            Text(model.statusTitle).fontWeight(.semibold).foregroundStyle(healthy ? Theme.emeraldText : Theme.warning)
            Group {
                if model.prefs.mode == .market, let url = model.snapshot?.sourceURL {
                    Link(model.statusDetail, destination: url)
                } else {
                    Text(model.statusDetail)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            if model.prefs.fee.enabled {
                Text("已扣手續費").foregroundStyle(Theme.emeraldText)
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(Theme.activeCard, in: .rect(cornerRadius: 6))
            }
            if !model.prefs.bank.isEmpty {
                Picker("匯率類型", selection: $model.prefs.mode) {
                    ForEach(RateMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).frame(width: 150)
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 2 : 6)
        .accessibilityElement(children: .contain)
    }
}

struct QuickBar: View {
    @Environment(ConverterViewModel.self) private var model
    @Environment(\.openURL) private var openURL
    private let presets = [("1千", 1_000), ("1萬", 10_000), ("10萬", 100_000), ("100萬", 1_000_000)]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(presets, id: \.1) { title, amount in
                Button { model.setAmount(amount) } label: {
                    Text(title).frame(maxWidth: .infinity, minHeight: 40).background(Theme.card, in: .rect(cornerRadius: 12))
                }
            }
            // 點一下直接開 LINE，長按有其他分享方式
            Menu {
                Button("用 LINE 傳送", systemImage: "message", action: sendToLine)
                ShareLink(item: model.shareText) { Label("其他分享方式", systemImage: "square.and.arrow.up") }
                Button("複製全部文字", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = model.shareText
                    model.show("已複製六種貨幣換算結果")
                }
            } label: {
                Text("LINE 分享").foregroundStyle(Color(UIColor(hex: 0x04260F)))
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 40).background(Theme.line, in: .rect(cornerRadius: 12))
            } primaryAction: { sendToLine() }
                .layoutPriority(1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .font(.system(size: 16, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func sendToLine() {
        guard model.snapshot != nil else { return model.show("尚未取得匯率，無法分享") }
        if let url = model.lineURL { openURL(url) }
    }
}
