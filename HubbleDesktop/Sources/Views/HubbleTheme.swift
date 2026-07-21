import SwiftUI

enum HubbleTheme {
    static let shell = Color(hex: 0x07111B)
    static let panel = Color(hex: 0x101C28)
    static let raised = Color(hex: 0x14212D)
    static let border = Color(hex: 0x263341)
    static let primaryText = Color(hex: 0xF2F4F6)
    static let secondaryText = Color(hex: 0xA7B0BA)
    static let tertiaryText = Color(hex: 0x6F7B88)
    static let cobalt = Color(hex: 0x3474F4)
    static let success = Color(hex: 0x70C476)
    static let warm = Color(hex: 0xE9B66B)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct SurfaceCardModifier: ViewModifier {
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(HubbleTheme.raised.opacity(0.76))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(HubbleTheme.border.opacity(0.9), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    func hubbleSurface(padding: CGFloat = 14) -> some View {
        modifier(SurfaceCardModifier(padding: padding))
    }
}
