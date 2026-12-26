import SwiftUI

struct Keypad: View {
    @Environment(ConverterViewModel.self) private var model
    let keyHeight: CGFloat
    @State private var taps = 0

    private let rows = [["7", "8", "9", "DEL", "AC"], ["4", "5", "6", "*", "/"], ["1", "2", "3", "+", "-"], ["0", "00", "000", ".", "="]]
    private static let names = ["DEL": "倒退刪除", "AC": "全部清除", "*": "乘", "/": "除", "+": "加", "-": "減", ".": "小數點", "=": "等於"]

    var body: some View {
        Grid(horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(rows, id: \.self) { row in
                GridRow { ForEach(row, id: \.self, content: key) }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }

    private func key(_ id: String) -> some View {
        Button {
            taps += 1
            model.press(.init(id))
        } label: {
            label(id)
                .frame(maxWidth: .infinity, minHeight: keyHeight, maxHeight: keyHeight)
                .foregroundStyle(id == "AC" ? .white : id == "=" ? Color(UIColor(hex: 0x03251A)) : Theme.ink)
                .background(background(id), in: .rect(cornerRadius: 13))
                .contentShape(.rect)
        }
        .buttonStyle(KeyStyle())
        .accessibilityLabel(Self.names[id] ?? id)
        .accessibilityIdentifier("key-\(id)")
    }

    @ViewBuilder private func label(_ id: String) -> some View {
        let size = min(36, max(23, keyHeight * 0.46))
        switch id {
        case "DEL": Image(systemName: "delete.left").font(.system(size: size * 0.82, weight: .medium))
        case "AC": Text("AC").font(.system(size: size * 0.78, weight: .semibold))
        case "*": Image(systemName: "multiply").font(.system(size: size * 0.8, weight: .medium))
        case "/": Image(systemName: "divide").font(.system(size: size * 0.8, weight: .medium))
        case "+": Image(systemName: "plus").font(.system(size: size * 0.8, weight: .medium))
        case "-": Image(systemName: "minus").font(.system(size: size * 0.8, weight: .medium))
        case "=": Image(systemName: "equal").font(.system(size: size * 0.8, weight: .bold))
        default: Text(id).font(.system(size: size, weight: .medium)).minimumScaleFactor(0.7).lineLimit(1)
        }
    }

    private func background(_ id: String) -> Color {
        switch id {
        case "AC": Theme.clearKey
        case "=": Theme.emerald
        case "DEL", "*", "/", "+", "-": Theme.operatorKey
        default: Theme.key
        }
    }

    private struct KeyStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.brightness(configuration.isPressed ? -0.1 : 0)
        }
    }
}
