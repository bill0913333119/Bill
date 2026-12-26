import SwiftUI

struct CurrencyPicker: View {
    @Environment(ConverterViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let replacing: String
    @State private var query = ""

    var body: some View {
        let hits = CurrencyCatalog.all.filter { $0.matches(query) }
        let favorites = hits.filter { model.prefs.favorites.contains($0.code) }
        let others = hits.filter { !model.prefs.favorites.contains($0.code) }
        NavigationStack {
            List {
                if !favorites.isEmpty { Section("收藏") { ForEach(favorites, content: row) } }
                if !others.isEmpty {
                    Section(query.isEmpty ? "所有貨幣（共 \(CurrencyCatalog.all.count) 種）" : "搜尋結果") { ForEach(others, content: row) }
                }
            }
            .overlay { if hits.isEmpty { ContentUnavailableView.search(text: query) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜尋國家、幣別、英文或代碼")
            .autocorrectionDisabled()
            .navigationTitle("更換 \(replacing)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }

    private func row(_ currency: Currency) -> some View {
        let favorite = model.prefs.favorites.contains(currency.code)
        return HStack {
            Button {
                model.replace(replacing, with: currency.code)
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    Text(currency.flag).font(.system(size: 30))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(currency.code).bold()
                            Text(currency.zh)
                            if model.prefs.codes.contains(currency.code) { Text("使用中").font(.footnote).foregroundStyle(Theme.emeraldText) }
                        }
                        Text("\(currency.place) · \(currency.en)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            Button { model.toggleFavorite(currency.code) } label: {
                Image(systemName: favorite ? "star.fill" : "star").foregroundStyle(favorite ? .yellow : .secondary)
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel(favorite ? "取消收藏 \(currency.zh)" : "收藏 \(currency.zh)")
        }
        .buttonStyle(.plain)
    }
}
