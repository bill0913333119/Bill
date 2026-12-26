import SwiftUI

struct CardList: View {
    @Environment(ConverterViewModel.self) private var model
    @Binding var sheet: HomeView.Sheet?

    var body: some View {
        GeometryReader { geo in
            // 間距與高度取整數並向下捨去：List 會把每列的小數高度進位，六列累積後會超出畫面
            let gap = (min(12, max(5, geo.size.height * 0.013)) / 2).rounded(.down) * 2
            let height = max(46, (geo.size.height / 6).rounded(.down) - gap)
            List {
                ForEach(model.prefs.codes, id: \.self) { code in
                    CurrencyCard(code: code, height: height) { sheet = .picker(code) }
                        .frame(height: height)
                        .listRowInsets(EdgeInsets(top: gap / 2, leading: 0, bottom: gap / 2, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                .onMove(perform: model.move) // 長按卡片即可拖曳排序
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollDisabled((height + gap) * 6 <= geo.size.height + 1)
            .scrollIndicators(.hidden)
        }
    }
}

struct CurrencyCard: View {
    @Environment(ConverterViewModel.self) private var model
    let code: String
    let height: CGFloat
    let onChange: () -> Void

    private var active: Bool { code == model.prefs.active }
    /// 依卡片高度縮放，iPad 會更大
    private var scale: CGFloat { min(1.6, max(0.88, height / 66)) }

    var body: some View {
        let currency = CurrencyCatalog.currency(code)
        HStack(spacing: 0) {
            Button(action: onChange) {
                HStack(spacing: 8) {
                    Text(currency.flag).font(.system(size: 31 * scale))
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 3) {
                            Text(code).font(.system(size: 18 * scale, weight: .bold))
                            Image(systemName: "chevron.down").font(.system(size: 9 * scale, weight: .bold)).foregroundStyle(Theme.muted)
                        }
                        Text(currency.zh).font(.system(size: 13 * min(scale, 1.35))).foregroundStyle(Theme.muted)
                    }
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 10)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .accessibilityLabel("更換 \(currency.zh)")

            Button { model.select(code) } label: {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(model.displayText(code))
                        .font(.system(size: 29 * scale, weight: .semibold))
                        .minimumScaleFactor(0.35)
                    HStack(spacing: 5) {
                        Text(model.detailText(code)).foregroundStyle(Theme.muted)
                        if model.isCustom(code) {
                            Text("自訂").foregroundStyle(Theme.emeraldText)
                        } else if let change = model.dayChange(code) {
                            ChangeLabel(percent: change)
                        }
                    }
                    .font(.system(size: 13 * min(scale, 1.3)))
                    .minimumScaleFactor(0.8)
                }
                .monospacedDigit()
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.leading, 4)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(currency.zh) \(model.displayText(code))")
            .accessibilityHint(active ? "輸入中" : "點兩下以此貨幣輸入金額")
            .accessibilityIdentifier("amount-\(code)")
            .accessibilityAddTraits(active ? .isSelected : [])

            Button(action: copy) {
                Image(systemName: "doc.on.doc").font(.system(size: 15 * min(scale, 1.3)))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 42).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .accessibilityLabel("複製 \(currency.zh) 金額")
        }
        .buttonStyle(.plain)
        .background(active ? Theme.activeCard : Theme.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(active ? Theme.emerald : .clear, lineWidth: 2))
        .contentShape(.dragPreview, .rect(cornerRadius: 16))
    }

    private func copy() {
        guard model.value(of: code) != nil else { return model.show("目前沒有可複製的金額") }
        UIPasteboard.general.string = model.amountText(code)
        model.show("已複製 \(code) \(model.amountText(code))")
    }
}
