import SwiftUI

enum Theme {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let navy = Color(UIColor(hex: 0x0B1F3F))
    static let emerald = Color(UIColor(hex: 0x0FA672))
    static let line = Color(UIColor(hex: 0x06C755))
    static let background = dynamic(0xFFFFFF, 0x071326)
    static let ink = dynamic(0x0B1F3F, 0xF2F6FC)
    static let muted = dynamic(0x53617A, 0x9FB0CA)
    static let card = dynamic(0xF3F5F9, 0x10223F)
    static let activeCard = dynamic(0xE6F7F0, 0x0D3338)
    static let hairline = dynamic(0xD9DFE9, 0x22385C)
    static let pad = dynamic(0xE9EDF4, 0x0B1A33)
    static let key = dynamic(0xFFFFFF, 0x1B3156)
    static let operatorKey = dynamic(0xDBE3EF, 0x2A4675)
    static let clearKey = dynamic(0x0B1F3F, 0x4468A4)
    static let emeraldText = dynamic(0x047852, 0x3FD9A2)
    /// 台灣慣例：漲紅跌綠
    static let up = dynamic(0xC42B32, 0xFF8A8A)
    static let warning = dynamic(0x8A5200, 0xFFC766)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

struct ChangeLabel: View {
    let percent: Double

    var body: some View {
        let flat = abs(percent) < 0.005
        Text((flat ? "" : percent > 0 ? "▲" : "▼") + String(format: "%.2f%%", abs(percent)))
            .foregroundStyle(flat ? Theme.muted : percent > 0 ? Theme.up : Theme.emeraldText)
            .accessibilityLabel(flat ? "持平" : "\(percent > 0 ? "上漲" : "下跌") \(String(format: "%.2f", abs(percent)))%")
    }
}
