import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

enum Theme {
    static let background = Color(hex: 0x07070B)
    static let surface = Color(hex: 0x10101A)
    static let electricViolet = Color(hex: 0xA855F7)
    static let violet = Color(hex: 0x7C3AED)
    static let cyan = Color(hex: 0x22D3EE)
    static let amber = Color(hex: 0xFBBF24)
    static let rose = Color(hex: 0xFB7185)
    static let mint = Color(hex: 0x34D399)
    static let recordRed = Color(hex: 0xFF3B5C)

    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.38)
    static let hairline = Color.white.opacity(0.08)

    static var signatureColors: [Color] { [electricViolet, cyan, amber] }

    static var signatureGradient: LinearGradient {
        LinearGradient(colors: signatureColors, startPoint: .leading, endPoint: .trailing)
    }

    struct CoursePalette: Sendable {
        let primary: Color
        let secondary: Color
    }

    static let coursePalettes: [CoursePalette] = [
        CoursePalette(primary: Color(hex: 0xA855F7), secondary: Color(hex: 0x6366F1)),
        CoursePalette(primary: Color(hex: 0x22D3EE), secondary: Color(hex: 0x3B82F6)),
        CoursePalette(primary: Color(hex: 0xFBBF24), secondary: Color(hex: 0xF97316)),
        CoursePalette(primary: Color(hex: 0xFB7185), secondary: Color(hex: 0xE11D48)),
        CoursePalette(primary: Color(hex: 0x34D399), secondary: Color(hex: 0x0EA5E9)),
        CoursePalette(primary: Color(hex: 0xF472B6), secondary: Color(hex: 0xA855F7)),
        CoursePalette(primary: Color(hex: 0x818CF8), secondary: Color(hex: 0x22D3EE)),
        CoursePalette(primary: Color(hex: 0xFDE047), secondary: Color(hex: 0x84CC16))
    ]

    static func palette(_ index: Int) -> CoursePalette {
        let count = coursePalettes.count
        return coursePalettes[((index % count) + count) % count]
    }

    static func gradient(for palette: CoursePalette) -> LinearGradient {
        LinearGradient(colors: [palette.primary, palette.secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let courseSymbols: [String] = [
        "atom", "network", "function", "flask.fill",
        "book.closed.fill", "globe.americas.fill", "cpu.fill", "chart.xyaxis.line",
        "brain.head.profile", "paintpalette.fill", "building.columns.fill", "stethoscope",
        "sum", "text.book.closed.fill", "laptopcomputer", "bolt.fill"
    ]
}
