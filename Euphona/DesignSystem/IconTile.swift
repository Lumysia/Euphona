import SwiftUI

struct IconTile: View {
    @Environment(\.theme) private var theme
    var symbol: String
    var accent: Color
    var side: CGFloat = 60
    var breathes = false

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.3)
            .fill(.linearGradient(colors: theme.tile(accent), startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: side, height: side)
            .overlay {
                Image(systemName: symbol)
                    .scaledFont(size: side * 0.42, weight: .semibold, relativeTo: .title)
                    .foregroundStyle(.white)
                    .symbolEffect(.breathe, options: .nonRepeating, isActive: breathes)
            }
            .accessibilityHidden(true)
    }
}
