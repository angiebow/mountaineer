import SwiftUI

struct HeroHeader: View {
    let title: String
    let subtitle: String
    let backgroundIcon: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Theme.heroTop, Theme.heroBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: backgroundIcon)
                .font(.system(size: 170))
                .foregroundStyle(.white.opacity(0.06))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusLarge, style: .continuous))
    }
}

#Preview {
    HeroHeader(
        title: "Mount Rinjani Summit",
        subtitle: "Lombok, Indonesia",
        backgroundIcon: "mountain.2.fill"
    )
    .padding()
    .background(Theme.background)
}
