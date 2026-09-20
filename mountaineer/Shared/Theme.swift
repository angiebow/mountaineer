import SwiftUI

enum Theme {
    static let background = Color(red: 0.05, green: 0.07, blue: 0.09)
    static let cardBackground = Color(red: 0.11, green: 0.14, blue: 0.17)
    static let cardBackgroundElevated = Color(red: 0.16, green: 0.20, blue: 0.24)
    static let accent = Color(red: 0.35, green: 0.66, blue: 0.90)
    static let heroTop = Color(red: 0.10, green: 0.19, blue: 0.25)
    static let heroBottom = Color(red: 0.03, green: 0.06, blue: 0.09)

    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.68)

    static let cornerRadiusLarge: CGFloat = 28
    static let cornerRadiusMedium: CGFloat = 20
    static let cornerRadiusSmall: CGFloat = 14
}

extension View {
    func darkCardStyle(cornerRadius: CGFloat = Theme.cornerRadiusSmall) -> some View {
        self
            .padding()
            .background(Theme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    func screenBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background)
    }
}
